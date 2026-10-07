# Pixfin

> The complete Pixfin specification in one document — the product, the technical stack, and the engineering conventions.

## Contents

- **[Part I: Features](#part-i-features)** — the product: core mechanic, screens, monetization, roadmap.
- **[Part II: Stack](#part-ii-stack)** — architecture (TCA), modules, persistence, widget/watch, observability, release tooling.
- **[Part III: Conventions](#part-iii-conventions)** — how every feature is built: TCA patterns, navigation, dependencies, testing, localization.
- **[Part IV: Marketing pipelines](#part-iv-marketing-pipelines)** — the App Store screenshots and previews made by the studio, the landing pages' screenshots, and the social video take. Go-to-market itself lives in the separate `RJLabs.Marketing.Pixfin` repo.

Cross-references name the part (Features / Stack / Conventions) plus a section number scoped to that part — e.g. "Stack §3.4" is §3.4 within Part II. Section numbering restarts in each part. A reference reading **Marketing repo §N** points into the separate `RJLabs.Marketing.Pixfin` README.

---

# Part I: Features

> Multi-metric 2D cartoon aquarium iOS app. Daily habits grow the tank.
> **v1 launch metrics:** steps + water (the two strongest aquarium-native inputs). Sleep ships in v1.1, mindful minutes in v1.2 — see §1 *Metric phasing* and §6 *Planned releases*.
> **Available in:** worldwide via the App Store (excludes China mainland)
> **Actively marketed in:** US + GB (English-speaking iOS users)
> **Localized to:** English (en-US), German (de), Spanish (es), French (fr), Italian (it), Portuguese (pt), Japanese (ja), Simplified Chinese (zh-Hans), Traditional Chinese (zh-Hant) — other locales fall back to English. App Store metadata is localized to the same nine (Part IV §3)
> **Monetization:** two subscriptions, $44.99/yr with a 7-day free trial or $9.99/mo, behind a hard paywall, and $22.99/yr with 3 days free on the special offer a cancelled purchase opens (Lifetime retired in 3.0.0); **ad-free forever** - no banner ads, no interstitials, no tracking
> **Launch channel:** organic TikTok/Instagram (per the steps-garden precedent's proven playbook).

---

## 1. Strategic context

This product is a **copy-with-twist** synthesis of two independently-validated precedents (named apps are deliberately not carried in this document; each is identified by its mechanic):

| Reference | Mechanic | Proof point |
|---|---|---|
| **The steps-garden precedent** (2026, JP solo dev) | Steps → grow pixel garden, widget-driven | $173k MRR, 393k downloads in 60 days, organic SNS-driven growth *(launch-spike figures; normalized to ~$115k/mo on ~20k downloads/mo as of the 2026-06-29 sweep — still EN-only, validating the worldwide-availability / EN-only bet)* |
| **The water-aquarium incumbent** (2017, DE solo dev) | Water intake → grow aquarium | $16.9k MRR, 867k downloads, 9-year retention |

**Competitor labels used throughout this document.** Named apps are deliberately not carried here; each rival is identified by its mechanic, and every label below is used consistently in Parts I–IV:

| Label | What it is |
|---|---|
| **the steps-garden precedent** | Steps → grow a pixel garden, widget-driven (the table above) |
| **the water-aquarium incumbent** | Water intake → grow an aquarium; ad-driven 12+, paywalls Watch + sync (the table above) |
| **the benchmark rival** | Steps + water tracker on the same Liquid-Glass / widget / Watch aesthetic; App Store Awards finalist, ~$37.5k/mo, paywalls the widget |
| **the cozy-companion leader** (also *the cozy leader*) | Self-care pet, ~$1.01M/mo, ~720k reviews; the emotional-reframe playbook |
| **the steps-creature gacha app** | Steps → collectible creature on a gem-grind F2P economy; the monetization anti-pattern |
| **the idle-aquarium incumbent** | Ad-supported idle aquarium; the "idle" framing Pixfin avoids |
| **the closest convergence** | Steps + aquarium, but built on a punishment/death loop; tiny and stalled |

**The gap:** no app combines step tracking with the aquarium-as-gamification mechanic. Pixfin owns this lane.

> **Competitive-lane update (2026-06-29):** generic *steps + water* dual-trackers now exist — at least three shipping apps pair the two metrics outright — so "combines steps + water" is no longer an unclaimed lane on its own. But **none wrap those metrics in the aquarium-gamification mechanic** — the specific synthesis (steps + water → grow a named aquarium creature) still appears unclaimed. The moat is the gamified-aquarium framing, not the raw metric pairing; the pitch should lead with the framing, not "we combine two metrics."

> **Deep competitive sweep (2026-06-30 — 24 apps across 5 tiers, 8 deep profiles):** the bet holds — **no app holds all three of Pixfin's pillars** (aquarium framing · steps+water · a named, biologically-maturing, *collectible* creature). The three closest rivals each hold exactly one and miss the other two: **the water-aquarium incumbent** (aquarium + water, *no steps, no growing/collected creature*; confirmed ~868k lifetime DL, ~$11k/mo, 4.64★, ad-driven 12+, paywalls Apple Watch + iCloud sync that Pixfin gives free); **the steps-creature gacha app** (steps → collectible creature, *no aquarium, no water*; ~1.85M lifetime DL but only ~$13–15k/mo on a gem-grind F2P economy with heavy churn — the monetization anti-pattern Pixfin inverts); and the key new find, **a steps + water tracker** — *the benchmark rival to watch.* It monetizes the **exact** steps+water pairing **and** the exact Liquid-Glass / widget / Apple-Watch aesthetic Pixfin bet on, pulling **~$37.5k/mo on only ~11k downloads/mo** (a 3.4× revenue-per-download premium over any plain tracker), an **App Store Awards 2025 finalist**, scaling hard (+271% reviews / 90d), and running live price A/B tests ($19.99–$34.99/yr · $99.99–$174.99 lifetime — which independently validate Pixfin's $29.99/yr + $79.99 lifetime). But the benchmark rival competes purely on stats/streaks and **structurally cannot show a growing creature**. The sharpened conclusion: the unclaimed lane is **not** "we combine steps + water" (the benchmark rival owns that pitch and is winning) and **not** "water grows a fish" (commodity — hobby devs cloned it in Dec 2025). It is specifically **the named creature that biologically matures and collects into a gallery, driven by steps + water.** Lead every asset with the *creature-attachment + collection loop*, never the metric pairing or the water-tracking utility. The window is narrowing as the benchmark rival scales the aesthetic — plant the creature-gamification flag now. *(Ad audit: the water-aquarium incumbent and its clones run zero paid ads — this cozy lane is won organically, validating the no-paid-ads / organic-social launch (Features §4 / §5 principle 6).)*

> **UA audit + cozy-leader teardown (follow-up sweep, 2026-06-30):** *The whole lane is won organically — paid user acquisition is not a competitive vector here.* Extending the prior water-aquarium ad scan, **the benchmark rival, the steps-creature gacha app and the idle-aquarium incumbent all run zero indexed paid ads** (per Meta + Google ad-library coverage). So even the **fastest-scaling, most-decorated rival (+269% downloads / +271% reviews in 90 days, an App Store Awards finalist) is scaling on pure organic + ASO**, with subscription revenue only switched on ~30 days before this sweep. This is the strongest confirmation yet of the no-paid-ads / organic-social bet: the budget belongs in creator seeding (Marketing repo §1) + ASO, never Meta/Google. **Teardowns of the two cozy-self-care audience leaders** sharpen the organic funnel (both EN-only — re-validating the EN-only-metadata bet the listing launched on, since superseded by the nine-locale metadata in Part IV §3): **the cozy-companion leader** (~$1.01M/mo, ~720k reviews, 4.95★, 5 years old) runs Pixfin's *exact* mechanic — "take care of your pet by taking care of yourself" — and wins on four moves Pixfin should copy: (a) it leads every store asset with the *emotional reframe* ("self-care finally feels rewarding"), never the mechanic; (b) it embeds user reviews as social proof inside the listing copy; (c) the pet's daily "adventures" (it goes exploring, returns with a story/souvenir) are a per-event shareable artifact; (d) it runs an owned community brand — a named fan community with its own Discord, TikTok and Instagram. **A six-week-old rocket in the same lane** (+4886% downloads / 14d) turns each completed real-world quest into an **AI "memory card"** (a custom illustrated image + a warm caption) and frames the Memories tab as *"your year, frame by frame… the thing you'll show someone when they ask what you've been up to"* — the share-artifact-as-product pattern, with an emotional mascot whose home-screen expression tracks progress and **no streak counter** (matching §5 principle 1). The Pixfin translation: lead with creature-attachment; make every milestone a captioned, collectible, shareable **card** — the §3.9 creature portrait card / completed-tank screen / gallery roster *are* that artifact, so design them as the show-off surface; foreground the §3.7.1 steps→swim→new-environment "open the app and your creature is somewhere new" moment as Pixfin's answer to the leader's pet-adventure beat; embed reviews in the App Store description; and stand up an owned community handle/hub alongside the Marketing repo §1 creator seeding. *(A named community hub — a Discord plus a dedicated social account — is the organic engine for the apps that have one.)*

> **Benchmark-rival review mining (Apple RSS, ~200 recent US reviews, 2026-06-30 follow-up):** the benchmark rival's own users hand Pixfin its two sharpest wedges. **(1) Design is its #1 praise theme by a wide margin** — "best designed app," "clean UI," "a joy to open," "chef's kiss" recur far more than any feature mention — confirming the lane is won on *aesthetic fidelity*, exactly the §3.0 / §3.18 Liquid-Glass + light/dark bet. But **(2) its rawest nerve is paywalling the widget + Apple Watch**: "widgets behind a paywall 🙄," "even the watch complications are locked," "best app, just that the widgets aren't free 😔" are among its most frequent complaints — it gates the precise glanceable-joy surface that drives its own praise. **Pixfin ships the home-screen widget (§3.1), the Apple Watch app + complications (§3.4), and iCloud sync (§3.5) all free** — a direct counter to that rival's loudest friction (and a concrete reason the §4 free tier must keep the widget unpaywalled forever). Two further reads: a recurring **"looks nice but doesn't *do* much / water feels pointless / least Apple-like"** cohort is the **demand-side proof of the creature gap** — a stats-only loop leaves that design without an emotional payoff, which is exactly what Pixfin's maturing creature supplies; and persistent **"widget doesn't update in the background / won't sync to watch"** bug reports make widget-freshness + watch-sync reliability (Stack §6–§7, §2.5) a concrete quality bar Pixfin must clear, not just match. **Growth-curve read** (inferred from a store-listing growth-delta snapshot, since download/revenue historicals were not available): it ran **free while its organic download curve compounded over the prior quarter and only switched its subscription on ≈30 days before the sweep** (revenue 60-/90-day growth = 0, 30-day = +3020%), so the paywall-backlash reviews concentrate in the post-flip v1.3.x builds — the *build-audience-then-paywall-the-widget* sequence is precisely what Pixfin's free-widget-forever stance sidesteps. *(One rival differentiator Pixfin lacks: AI "Smart Walking Plans," praised in several reviews — noted, not adopted; goal-setting AI cuts against Pixfin's calm, no-pressure framing.)*

> **New-entrant scan (2026 releases sorted by growth, 2026-06-30 follow-up):** the three-pillar moat survives a sweep of everything new in the lane. **(1) The 2026 aquarium flood is hobbyist tank-management utilities** — roughly eight new logbook/tracker apps for people with *physical* tanks (water-parameter / livestock / maintenance logs), plus fish-ID scanners and a couple of ambient/ASMR aquariums — adjacent keyword space, a different product, none gamifying a habit. **(2) The "steps → virtual creature" micro-category is exploding** — roughly nine tiny 2025–26 entrants, including one steps-grow-a-plant variant, plus one real breakout at ~10k downloads/mo and +355% reviews/90d — but that one is a walk-*RPG-quest*, not a creature. This **validates "your activity grows a virtual companion" as a hot 2026 trend** (useful demand proof), but every entrant is **steps-only, a generic pet/blob, with no water, no aquarium, and no biological-species collection**, and almost all are tiny — the "step → creature" novelty is *commoditizing*, so Pixfin's edge must rest on the aquarium + water + species-realism + named-gallery pillars, not "steps grow a creature" alone. **(3) The single closest convergence** ("your steps keep your fish tank filled… unlock fish from guppy to great white") pairs steps + aquarium but **(a) is built on a punishment/death loop** — *"let it run dry and your fish don't make it,"* the exact §5-principle-1 anti-pattern Pixfin rejects — **(b) is single-metric** (water is only the visual fill, not a logged habit), **(c) has no biological maturation or named-creature gallery** (gacha unlock of generic fish), and **(d) is a tiny stalled solo project** (235 lifetime downloads, ~40 DAU, $0, last meaningful update Apr 2026). It proves the steps+aquarium pairing is *thinkable* and stands as a cautionary example of the punishment loop — not a threat. **(4) The steps+water dual-metric lane the benchmark rival owns has no new *gamified* entrant** — only plain new water trackers; the 2026 Health & Fitness gold rush is GLP-1 / peptide / weight trackers, off Pixfin's lane entirely. **Net: the three-pillar intersection (aquarium · steps+water · named biologically-maturing collectible creature) remains unclaimed; the two things to keep watching are the fast-spawning step-creature micro-category and that closest convergence, and the §5 no-punishment principle is independently re-validated as a live differentiator.**

**The expansion:** Pixfin goes further than either reference by being **multi-metric** over time - steps first, with sleep and mindful minutes planned to feed other parts of the tank ecosystem.

### Metric phasing (the v1 cut)

Multi-metric is the long-term vision but it's **unproven in this product category** — both reference apps succeeded with a single metric. To de-risk launch and preserve "Pixfin learned a new trick" re-engagement pushes for post-launch updates, the metric set ships in three phases:

| Version | Metrics live | Marketing hook |
|---|---|---|
| **v1.0** (launch) | **Steps** | *"Walk → grow your aquarium."* The metric with the strongest aquarium-native semantics, and the one that arrives passively from HealthKit with nobody having to remember anything. One loop, no metric-combination algorithm to calibrate. |
| **v1.1** (~2 months post-launch) | + Sleep | *"Pixfin just learned to dream — your sleep now lights the tank."* Sleep duration drives day/night lighting cycles + nocturnal creatures. Re-engagement push for v1 cohort. |
| **v1.2** (~4 months post-launch) | + Mindful | *"Calm minutes hatch rare jellyfish in your reef."* Mindful minutes spawn rare jellyfish + slow-bloom anemones. Second re-engagement push. |

**Why this phasing instead of all-four-at-launch:**

- **Reference-app proof points are single-metric.** The steps-garden precedent ($173k MRR) and the water-aquarium incumbent ($16.9k MRR) both ship single-metric. Multi-metric tank gamification has zero validated proof points in the wellness-app space.
- **Marketing pitch stays tight.** One metric fits in a 5-second TikTok demo (*"Walk → grow aquarium"*). Four metrics requires explanation, weakening organic-virality math.
- **Engineering effort drops.** One metric → element loop, no weighted-combination algorithm, no tail-behavior policy ("what if the user walks but does nothing else?"), no 6-stage stage-name decision blocking `TankFeature`.
- **Each new metric becomes a re-engagement event.** Adding sleep at v1.1 is a push notification + App Store update screenshot — better marketing than launching with everything at once and never having "what's new" copy.
- **Onboarding shrinks.** The HealthKit screen requests one permission, steps read, instead of four. Sleep + mindful permissions deferred to in-app prompts when those features ship.

**The differentiation argument still holds.** "Multi-metric vs single-metric" is the v1.2 framing. v1.0 differentiation lives in the rest of the stack — aquarium vs garden, fluid creature animation (fish + octopus + jellyfish + seahorse + giant squid), real-species educational layer, creature naming, Liquid Glass + light/dark + iPad-first chrome, ad-free + privacy-strong stance — a **4+** rating with no ads or tracking, vs the water-aquarium incumbent's ad-driven **12+** (2026-06-29), a real family-safe App Store merchandising edge, not just a privacy nicety. That stack alone is substantially differentiated from the steps-garden precedent. Multi-metric is the icing, not the cake.

**Validated demand (App Store keyword research — original 2026-04-25; refreshed 2026-06-29. Figures are popularity / difficulty, Apple App Store):**
- "fish tank" — **44 / 22 US · 42 / 19 GB** — the standout: highest popularity of any low-difficulty on-theme term, and even easier to rank in GB. Drives the keyword-field `tank` token (recombines with subtitle "fish").
- "virtual aquarium" — **29 / 20 US** (re-confirms the prior ~28 cross-market signal)
- "cartoon aquarium" — **22 / 18 US** — lowest-difficulty aquarium term and on-brand for the 2D-cartoon art. *Replaces the retired "pixel aquarium" line (17–18 popularity) — that term no longer applies post-art-pivot.*
- "step tracker garden" — **16 / 12 US** — the steps-garden precedent's own category descriptor (it ranks #1); a metadata mention to ride the competitor's term, not a headline target.
- High-volume but launch-prohibitive difficulty (reached via cross-field recombination, **not** chased as ranking targets): *aquarium* 92 / 38, *water tracker* 87 / 37, *pedometer* 90 / 39, *habit tracker* 88 / 40.

---

## 2. Core mechanic

### The loop
1. User connects HealthKit on first launch (steps read)
2. Pixfin reads steps passively from HealthKit; the tank sets a daily walking goal from the user's own week (§3.7.3), and optional walk reminders nudge a walk at the times the user picks
3. Walking grows the tank's one creature, stage by stage, and moves it through the journey's scenery
4. Home-screen widget shows the live tank state — updates throughout the day
5. Milestones (rare fish appearing, plant blooming, tank completion) trigger push notifications
6. The mature creature gets archived to the **creature gallery** as a named character (per §3.9); the tank itself is replaced when the user starts a new one
7. User starts a new tank with a different theme/seed

### Multi-metric input mapping

| Metric | What it grows | Source | Ships in |
|---|---|---|---|
| **Steps** | Fills the tank's one bar, which is the creature's growth bar: it carries one segment per growth-stage transition, each segment walked advances the creature one stage, and the full bar matures it and completes the tank. The creature does **not** change size between stages - progression is shown via the per-stage sprite (form / coloration / biological detail) at a constant on-screen size. Walking also drives **creature motion + environment shift**: the creature swims across the tank toward a new "place" and the scenery (backdrop tone, depth, subtle cues) shifts with the journey. Lifetime steps feed the §3.9 lifetime stats header (the gallery's "Steps" total). | HealthKit auto | **v1.0** |
| **Sleep duration** | Tank lighting cycles (day/night), rare nocturnal creatures | HealthKit auto | v1.1 (~2 months post-launch) |
| **Mindful minutes** | Rare jellyfish, slow-bloom anemones | HealthKit auto (or manual) | v1.2 (~4 months post-launch) |

The full multi-metric pitch - "unified habit dashboard disguised as a charming 2D cartoon aquarium" - is the long-term vision. v1.0 launched as a **steps + water dual-metric** app; since water's removal (§1) the aquarium responds to walking alone, and sleep + mindful remain the planned re-engagement pushes per §1's phasing rationale.

**One-creature-per-tank mechanic** - directly modeled on the steps-garden precedent's "one plant per pot" pattern: each tank stars exactly one marine creature (a fish OR a non-fish species - see §3.7.1's species roster), which begins at stage 1 and advances through its species's growth stages until reaching `mature`. **Steps drive everything: every growth segment walked advances the creature one stage (a sprite change at a constant size, never a size increase), the walk moves it through the journey's scenery, and the full bar archives the tank** (see §3.7.1 for the full semantics). Beyond the creature, the v1.0 tank is the theme backdrop + journey scenery only - user-placed decor is deferred (per §3.13). This mirrors that precedent's proven viral mechanic with maximum fidelity (single focal entity per "pot/tank") while owning the aquarium category. The creature is nameable, gets a species roster from the tank's theme, and ultimately archives to the gallery as a distinct character - a roster of named creatures accumulates across tanks the way the precedent's flower collection does.

---

## 3. v1 feature set

Each feature is mapped to the research finding (**SG** = a steps-garden-precedent review, **WA** = a water-aquarium-incumbent review, **X** = cross-app pattern). Competitor apps are identified by mechanic rather than by name throughout this document — §1 defines each one.

### 3.0 — Navigation structure

Pixfin uses a **4-tab bottom bar** on iPhone and a **`NavigationSplitView` sidebar on iPad** (both shipping in v1): the iOS HIG canonical pattern, kept deliberately minimal.

| Tab | Icon | Backing feature | What it shows |
|---|---|---|---|
| **Home** | custom leaf / sprout | `TankFeature`, or `ThemePickerFeature` with no tank | Active in-progress tank (tank scene + day counter + segmented progress + share). **With no tank it is the new-tank flow's theme step** - see *The Home tab with no tank* below |
| **Progress** | `chart.bar` | `ProgressFeature` | Goals met, the plan, Your companion, Your steps, Changes, Activity level, the activity calendar, personal bests and tank records (§3.19) |
| **Gallery** | `square.grid.2x2` | `GalleryListFeature` | Species collection grid (each cell = one *species* in the bundled catalog, grouped by biome) + collection-progress header + Encyclopedia entry |
| **Settings** | `gearshape` | `SettingsFeature` | Permissions, appearance, sound, help, about, legal |

**The Home tab with no tank is the new-tank flow's theme step, not an empty room.** It used to be an empty state: a sparkle glyph, *"Your reef awaits"*, a line of copy and a **"Create your first tank"** button whose only job was to push that same theme step. That is a screen asking permission to show a screen - and under the hard paywall (§3.16) the only person who ever reached it was a subscriber who had just declined the paywall's creature carousel, since anyone without a subscription is stopped at launch and anyone mid-tank has a tank. The tab's job with no tank is to get you one, so it now *is* the first step of getting one.

**One reducer, two mounts.** `ThemePickerFeature` is the tab's navigation **root** when `currentTank == nil`, and a pushed `Path` element over a *completed* tank when "Start a new tank" is tapped - that one stays pushed so the user can back out and keep looking at the creature they just finished. A root gets no back chevron, which is correct: there is nothing behind it. The root's state is held rather than seated on demand, because "the tank went away" is not something a reducer can observe - it only sees actions, and nothing sends one when `@Shared(.currentTank)` is cleared from elsewhere.

**Four things moved with the empty state, and each is worth knowing.** The hard gate travelled to the first step that moves the flow forward - Continue on the root theme step - because with no CTA in front of the flow there is no tap left to gate (§3.16). The `tank_create_first_tapped` event is **retired** and nothing replaces it: a user with no tank now arrives at `theme_picker_viewed` with no tap in between, so that is the top of the funnel on that side (Stack §11). And `tank_viewed` no longer fires for a tab with no tank at all, because `TankView` is not built - the tab announces `theme_picker` instead, which `TankNavigationStackFeature.State.rootScreen` is what decides.

**The fourth is the one that would have been fatal to miss: the hard paywall's cover moved off `TankView` and onto the navigation stack.** The state slot is still Tank's, seated by `evaluateHardGate` as before - only the `.fullScreenCover` moved. It had to: `TankView` is not mounted when there is no tank, and **a fresh install straight out of onboarding has none**, so the gate would simply never have appeared for exactly the users it exists to stop. A gate that silently does not present is worse than no gate, because nothing about the app looks wrong. The cover goes up only while the Tank tab is selected, which is why the gate brings that tab forward (§3.16).

**A consequence to know: `TankView` is now built mid-session, and that had to be guarded.** It is not mounted while the tab is rooted on the theme step, so the instant a tank is seated SwiftUI builds it fresh and its `.onLoad` fires - where it used to fire once at launch and never again. Two things already report that moment: the naming step's confirm (through Tank's `tankStarted` delegate, beside `tank_created`) and a CloudKit restore. Unguarded, the first tank of every install recorded `$screen: tank` and `tank_viewed` **twice** - and `tank_viewed` is the denominator every other tank-tab number is divided by. `TankFeature.State.tankReportAlreadyMade` is set by whichever action seated the tank and consumed by the next load, so exactly one load is suppressed.

**And the theme step does not mount while that cover is up**, which is this tab's version of the covered-load rule (Stack §11): a screen that arrives covered reports nothing until it is revealed. `TankFeature` enforces that inside its own analytics, and the picker cannot - it announces itself from `.onLoad`, and a parent cannot suppress a child's analytics, because `Scope` runs the child before the parent's own `Reduce` ever sees the action. Withholding the *mount* is the only lever left. The consequence is that this is the one revealed screen that reports itself, so the reveal handler stays silent for it; a *pushed* picker is the opposite case and the reveal has to speak for that one.

**Tab bar styling:** Liquid Glass material (per Stack §3.0); SF Symbol icons; HIG-stock layout. No custom rendering, no per-tab badges, no animated icons in v1.

**Non-tab features surface contextually:**

| Feature | How it appears |
|---|---|
| `WalkRemindersFeature` | Modal sheet from the Reminders quick-stat pill on the Home tab (§3.15) - the schedule's only door |
| `HealthSyncFeature` | Invisible — background coordinator, no UI surface |
| `ThemePickerFeature` | The **root of the Home tab whenever there is no tank**, and a pushed step over a completed one (from "Start a new tank"). One reducer, two mounts. Theme is chosen per tank, no persisted default |
| `EncyclopediaFeature` | Long-press on a fish opens species detail (per §3.12); a **"Browse all species"** button in the Gallery tab's navigation bar, beside Share, opens the full encyclopedia. It sat beneath the grid until the §3.9 collection rework put 32 cells and five section headers above it - a browse destination reached only by scrolling past everything is one nobody reaches |
| `OnboardingFeature` | Full-screen takeover before the tab bar exists; rerunnable from Settings → Help → Replay onboarding tour |
| `PaywallFeature` | Modal sheet from multiple entry points (per §3.16) |
| `WhatsNewView` | Pushed from Settings → About → What's New, and auto-presented as a sheet on the first launch after a major or minor update (per §3.22). Store-less - a read-only leaf, like the legal screens |

**Why the fourth tab went to Progress and not the Encyclopedia:** a fourth tab was held off to keep the bar calm, and the plan the onboarding tour promises is what earned one - it had nowhere to live, and the unlabelled Stats pill that reached its charts was found by 24 of the 79 people who opened a tank in 60 days. The Encyclopedia keeps its two entry paths (long-press on fish + the Gallery's Browse all species).

**iPad behavior (v1, first-class):**

- SwiftUI's `TabView` adapts automatically to `NavigationSplitView` on iPad in iOS 26 — same destinations, sidebar layout, no separate code path.
- The SpriteKit aquarium scene scales to use the available canvas (larger tank, more visible at once).
- Gallery uses a multi-column grid on iPad (more completed tanks per row).
- Settings uses the standard iPad two-column master-detail layout (sidebar list + detail pane).
- Widgets use larger families where appropriate (lock-screen + iPad home-screen variants).
- All snapshot tests run in both iPhone and iPad size classes (per Stack §10).

### 3.1 — Real-time home-screen widget
- **Source:** SG "I just glance at home screen and feel motivated" (most-cited 5★ theme)
- Shows current tank state, animated where iOS allows (timeline reloads)
- Multiple widget sizes: small (single fish), medium (tank slice), large (full tank)
- Lock screen widget variant
- **v1.0 status - shipped.** Built as the `Widgets` package target (`TankWidget`), mounted by the thin `Widget/` extension. Ships **seven families**: system small / medium / large + the **iPad-only extra-large**, plus the three lock-screen accessory families (circular / rectangular / inline). Renders a *static* snapshot - creature sprite + steps bar + "Day N · stage" caption - derived from the same `ProgressionBudgets` rules as the home tab (no live SpriteKit; see Stack §7), **over the tank's own water**: its journey's colours, light rays and a still frame of its particles, always on the journey's dark palette under the white type, and Still Water on the tile with no tank. **Under the bar, today's walk (§3.7.3):** the small tile puts its ring ahead of the bar, and the larger tiles add a row - the ring, *"Today 2,900 / 4,800"*, and the time left or *"Goal met"*, which a short medium tile drops before it would cut the name. **On the lock screen** the ring is today's walk (a check once met), the rectangular family adds *"Today 2,900 / 4,800"* or *"Goal met"* under the tank's bar, and the inline line says today's count - the watch face's three views too (§3.4). Any family with no walk to draw stays as it was. The app keeps it fresh by writing a `WatchTankSnapshot` to a shared App Group file on every change, which the widget reads (works in Debug + Release alike). **Tap-through:** tapping the widget deep-links into the app and surfaces the Tank tab. **Analytics:** `widget_active` (adoption - which families are installed, recorded once per process at its first activation, so a background relaunch nobody opens records nothing; Stack §7) + `widget_opened` (tap-through, carrying the creature context below, so "does tap-through rise as the creature nears mature" is answerable rather than a bare family count).

### 3.2 — Fluid fish animation
- **Source:** WA "fish are cardboard cutouts," "robot fish," "no fin or tail movement" (cited 3+ times)
- Real swim cycles using SpriteKit (sine-wave body curvature, fin oscillation, gill animation)
- Idle behavior: drifting, schooling, occasional darting
- Distinct movement patterns per species
- **Tap reactions:** single tap on a fish triggers an in-place reaction (leap, dart, bubble blow) — small delight, no UI takeover. WA: EvBunny (4★) "tap fish to leap into the air"; mink'smissing (5★) "fish do little flips."

### 3.3 — Apple HealthKit integration
- **Source:** WA "subtracted a star because no Apple Health integration" (most-cited WA pain)
- **Surface:** read step count - nothing else, and nothing is written. Sleep (v1.1) and mindful minutes (v1.2) extend the same `HealthKitService` protocol in-place per §1's metric phasing.
- **Implemented as `HealthSyncFeature`** - a TCA reducer with no UI surface (per §3.0's non-tab table), mounted by the eventual `AppRoot` parent. Its two jobs:
  1. **Probe access + arm the observer on every launch - never re-request.** The permission *request* lives in onboarding (§3.10): its "Continue" CTA presents the Health sheet before the app is reachable (App Store Guideline 5.1.1(iv) - there is no in-app skip), so by launch access is already decided. The feature dispatches `.start` on each app launch to read steps access (`stepsReadAccess()`) and arm the step observer - it does **not** call `requestAuthorization()`. That call would be a redundant no-op once access is decided (and a stray re-prompt if it somehow weren't), so it was removed; `.start` picks up a permission the user toggled in the Health app without ever presenting a sheet itself. A user who declined re-enables in the Health app (surfaced via Settings → Apple Health, §3.17), not a launch re-prompt. **The same probe re-runs on every return to the foreground** (`.refreshAccess`, sent by `AppFeature` off the root view's `scenePhase`). A return is an activation after the scene has been in the background: a trip to the Health app or iOS Settings, and also the first open of a process that launched in the background, whose own launch probe ran with nobody looking. A normal launch only passes through `.inactive` on its way to active, and so does a Control Center pull-down, so neither doubles a probe. `AppFeature` tracks the phase itself rather than an active/inactive Bool, and receives the phase the view appears in as well as every later change: a Bool could not tell a launch activating from a background launch being opened, and it relied on SwiftUI delivering an intermediate `.inactive` on the way to `.active`, which it is free to coalesce. It is the only way a grant made in the Health app reaches a process that is already running - nothing in the system reports it - and every surface that sends the user there brings them straight back: the tank's connect prompt under the steps bar, the Settings row (§3.17) and the Progress tab's prompt (§3.19). Before it, all three kept showing the pre-trip answer, and the step observer stayed unarmed, until the app was next killed; a device report of "turned Steps on in Health, came back, nothing changed" is what surfaced it. The same return has Settings re-read its two permission rows (`.refreshStatus`, which also covers notifications) and the Progress tab re-read its steps cards (`.refreshStepsAccess`), both through `AppFeature.reprobePermissions`, whichever tab is showing; `TankFeature.foregroundChanged` has a presented reminders sheet re-read notification permission (§3.15). **Closing the Settings replay of the tour re-runs both as well** (`SettingsFeature.Delegate.onboardingReplayClosed`, forwarded by `AppFeature` through the same helper the return uses). The replay is the one place after launch that can put Apple's sheet up, and it presents the sheet over the app, so a grant made there involves no return at all. The group it matters for is small and badly served without it: someone who swiped past the Health page on their first run (§3.10) has never been asked, so Health has no Pixfin entry to toggle - an app is listed there only once it has requested access - and the three surfaces above all lead there. The replay's Connect button is their only route to the sheet, and until this its grant left the observer unarmed, the tank's prompt up and Settings reading "Not connected" until the app next left the foreground. Every close counts, a swipe down included, since the tour can be closed after its Health page.
     - **Open Health opens a guide first, then iOS Settings.** Onboarding's Open Health (the blocked Health page and the plan page's no-steps ask), the tank's connect prompt and the Progress tab's put up `SharedUI.HealthAccessGuideSheet`, over a pinned Go to Settings that opens Pixfin's own page in Settings (`openSettingsURLString`). **That page has no Health row in iOS 27** (a device recording on 2026-09-30 shows Siri, Search, Notifications and Mobile Data only), so the path is six taps: back to Apps, search for Health, Data Access & Devices, Pixfin, Steps, and **Full Access**, rather than Limited, which reads only from the day access was first asked for while the plan is set from the week before it. Each step is a card with the screen it happens on drawn inside the widget how-to's `PhoneMockup` (`HealthSettingsMockup`, measured off that recording, a finger on the thing to tap), then a last card sending the reader back to Pixfin. **On an iPad the pictures are of an iPad** (`PadHealthSettingsMockup`, measured off a recording of the Simulator's iPad Pro 13-inch): Settings lists its sections down the left there, so step 1 taps Apps in that list (its `.Pad` key) where a phone goes back, which works whether Settings opens on Pixfin's page or, as the recording's did, on General; the Simulator's Sources lists no apps, so the last three screens are the phone's, laid out in the iPad's column. The rows a step is about carry iOS 27's own words in each language, read from the simulator runtime (`PSSystemPolicy`, `HealthSettingsSpecifiers`, `WellnessDashboard`, HealthKit's data types, `HealthUI`); every other row is a stand-in. `TouchMark`, the finger, moved to `SharedUI` for it. The prompts opened the Health app and named its path in a sentence until then, which a reader had to hold across the app switch. Settings' Apple Health row opens the guide too while steps cannot be read, and the Health app otherwise (§3.17). Each surface counts the guide's button apart from the tap that opened it: `onboarding_health_guide_settings_tapped { step }`, `tank_health_guide_settings_tapped` and `progress_health_guide_settings_tapped`, with their prompt's payload; `onboarding_health_kit_settings_opened` now counts opens of the guide, where rows before it are trips to Health.
  2. **Subscribe to `HKObserverQuery` step updates, and read the count outright on every return to the foreground.** A long-running effect consumes `healthKitService.stepUpdates(since:)` — anchored at the **active tank's `startedAt`** (re-anchored via `.reanchor` when a new tank starts), so `currentLifetimeSteps` counts steps *since this tank began* and the bar stays valid across midnight (the old `startOfDay` anchor reset it daily; a fixed lifetime anchor instead leaked the whole device-lifetime total through the snapshot delta) — and writes the latest count into `@Shared(.appStorage) currentLifetimeSteps`. After every write the feature calls `WidgetCenter.shared.reloadAllTimelines()` so the home-screen widget reflects the walk on its next render. Background delivery is enabled at hourly frequency — high enough for "live-feeling" widget updates without burning battery.

     **The observer alone is not enough, and the gap it leaves is the one users notice.** It fires when HealthKit *writes a batch of samples*, not per step - the motion coprocessor flushes in chunks - so in the foreground it is minutes apart at best, and while the app is away that hourly cap is the ceiling. Nothing re-read the count on a return, so somebody who walked three thousand steps and opened the app met the number it had shown before they left, until the observer happened to fire. `.refreshSteps` closes it: a one-shot `cumulativeSteps(since:)` at the active tank's anchor, sent by `AppFeature` on the same return that re-probes access (item 1 above), and **not** on a launch's own `inactive → active` hop, where the observer arming has just delivered the count anyway. It is deliberately separate from that probe, which reads a 60-day window and throws the number away, using only whether it is greater than zero. Guarded on access and on a tank - a tankless read anchors at `.distantPast` and pulls the whole device-lifetime total into the slice - and deduped downstream, since `stepCountReceived` drops a count that repeats the one it holds, so a return with nothing walked costs a query and nothing else. The bar then *travels* to the new count rather than cutting to it (§3.7) - and because the drawn count was held back for the whole time the app was away, what fills in is the entire walk rather than only the part that arrived after the last background delivery.
- **Per-tank delta:** `Tank.tankStartStepsSnapshot` is captured at tank-creation; the steps bar renders `currentLifetimeSteps - tankStartStepsSnapshot` (per §3.7.1 ramp). HealthSync only owns the lifetime counter; the subtraction lives in `TankFeature`.
- **Authorization signal - steps read, probed.** Apple hides read-auth status for read-only types (privacy), so `stepsReadAccess()` probes the only positive signal Apple gives - a successful read, where any steps in the last 60 days prove access. Settings shows it as the Apple Health row (§3.17); the Progress tab gates its steps cards on it (§3.19). The request is **steps read** only. Reads from a denied source return 0 silently. The rule that goes with that: never let one permission stand in for another.
  - **A read that cannot open the store is a third answer, not a denial.** HealthKit's store is encrypted while the device is locked, so a read made then fails with `errorDatabaseInaccessible` whatever the permission is. `stepsReadAccess()` is therefore three-valued (`.readable` / `.notReadable` / `.unknown`), and `.unknown` is that one error only: `errorNoData`, `errorAuthorizationNotDetermined` and every other failure still mean "not readable", because a denied read cannot be told from an empty one and widening the set would turn real denials into a question nobody answers.
  - **Why it matters: background launches.** HealthKit's own background delivery does not relaunch an app while the device is locked (per Apple DTS), but a WatchConnectivity message can, and that is the likely source. Before the split, 12 devices with step access read `granted: false` only in background sessions - 48 of 421 background probes over 30 days - and every one of them read `true` at other times, usually on the next launch. The false answer left the step observer unarmed for the rest of that process, so the delivery was lost, and in 2.1.2 users who then opened the app saw the connect prompt and tapped it with Steps already on.
  - **Every caller keeps the answer it last had on `.unknown`.** HealthSync reports nothing and arms nothing (below), Settings keeps its Health row's answer and reads "Checking…" if it never had one (§3.17), and the Progress tab waits rather than prompting (§3.19). Onboarding alone keeps the Bool form, `hasReadableSteps()`: a tour is only ever read with the device unlocked, and it re-reads on every activation anyway.
- **Delegate surface:** `Delegate.stepsUpdated(Int)` and `Delegate.healthAccessChanged(Bool)`. The parent (`AppFeature`) forwards `stepsUpdated` into `TankFeature`'s `progression(.stepsChanged)`, so a step delivery that lands the final bar matures the creature and completes the tank, whether the app is in front of the user or relaunched in the background. (It used to fire a completion push in that second case; §3.6 has why that was removed.) `healthAccessChanged` surfaces a "reconnect Health" banner in Settings.
- **Background relaunch (terminated app).** The step observer is armed at **process launch** (the root store is created in the app delegate and dispatches `RootFeature.launch`, not from a view — see Conventions §9), so a HealthKit background delivery can relaunch a killed app and run the observer → `stepsChanged` → completion → push. The observer calls HealthKit's completion handler *after* the step read (not synchronously), so iOS keeps the process alive long enough to process the delivery. Best-effort and device-only-testable: bounded by HealthKit's ~hourly delivery cadence and iOS's background-execution budget (the backgrounded-but-alive case is more reliable than the fully-terminated case).
  - **A background relaunch is not UI-less, and nothing may assume it is.** SwiftUI connects the scene and loads the views with nobody looking - PostHog shows it on essentially every background launch, 423 background `tank_viewed` against 419 background HealthKit probes over 14 days - so a view hook that stands for "someone is looking" has to wait for an activation as well. The tank's launch report (Stack §11), the What's New auto-present (§3.22) and widget adoption (Stack §7) all do. A launch that connects no scene at all still exists too, which is why the observer is armed from the app delegate rather than from a view.
  - **A launch on a locked device learns nothing about steps access, and changes nothing because of it.** Its probe answers `.unknown` (see *Authorization signals*), so HealthSync keeps `canReadSteps` as it was, emits neither `healthAccessChanged` nor `health_sync_authorization_changed`, does not count the probe as its first resolve, and does not arm the observer. It asks again when protected data becomes available - `ProtectedDataService`, wrapping `UIApplication.protectedDataDidBecomeAvailableNotification`, in a wait that exists only while the last probe answered nothing and that any real answer cancels - and on the process's first activation (item 1 above).
- **Required Info.plist + entitlements:** `NSHealthShareUsageDescription` + `NSHealthUpdateUsageDescription` (localized in `App/Localization/InfoPlist.xcstrings` per Stack §3.3) and the `com.apple.developer.healthkit` entitlement on the iOS app target. The update (write) string is never shown, since nothing is written; it stays because App Store validation (ITMS-90683) asks a bundle that references HealthKit for both purpose strings (Stack §2.4), and it says plainly that Pixfin saves nothing to Health.

### 3.4 — Apple Watch companion
- **Source:** WA "wonderful additions would be Apple Watch support" (multiple requests)
- **Tank glance - the whole watch app.** The current creature, today's walk as a ring (a check once the goal is met) with the tank's steps as a thin bar under it, and a "Day N · stage" caption, all derived from the synced snapshot via `ProgressionBudgets`; with no walk to draw the ring is the tank's and there is no bar, and with no tank a "start a tank on your iPhone" empty state. It carries the snapshot onto its own clock when it becomes active and at each midnight while it is open, as the complications' timeline does, so the day and the ring turn over on the wrist rather than at the phone's next push. It draws over the tank's own water, as the home-screen widget does (Stack §7), and on black while the wrist is lowered, where the always-on display wants no lit colour. It is a single page.
- **Complications showing today's walk and the tank** - circular (today's walk as a ring, a check once the goal is met), rectangular (name · day, the day dropped where a long name needs the line, the tank's steps bar, and *"Today 2,900 / 4,800"* or *"Goal met"* under it) and inline (today's count, the word cut before the numbers where the line is short), each keeping the tank's steps with no walk to draw - the lock screen's own views (SharedUI's `TankAccessory`). They read the last synced snapshot, so they render without the watch app running - but never verbatim. The day counter is baked into that snapshot by the phone at push time, and the phone pushes on gameplay *change* rather than at midnight, so every timeline entry re-projects it onto its own date and the timeline carries a next-local-midnight entry to land the roll-over on the boundary instead of whenever the next delivery happens to arrive. The per-tank steps bar is not day-scoped and rides through unchanged; today's walk is, and starts the new day from no steps against the last goal read. Rendering the stored values straight through left the wrist a day behind until the next step delivery, which can be most of a day - the same bug the phone's tank screen had on a different mechanism, and the one the home-screen widget never had. The old hourly reload policy was no fallback: it re-ran the provider, which recomputed nothing, so it spent a watch's scarce refresh budget re-rendering the identical stale entry.
- **Haptic milestones** - a tap on growth-stage advances, a celebration buzz on tank completion, and the `.success` payoff when a delivery closes today's ring, detected from snapshot transitions on the wrist: one buzz a delivery, the heaviest, and only while the app is open.
- **Sync:** the phone is the source of truth; state flows over `WatchConnectivity` because App Groups don't cross the device boundary (see Stack §2.5).

### 3.5 — iCloud sync (free tier)
- **Source:** SG "lost data on device migration," WA "asks for info again on iPad" (X)
- Free for all users — not behind paywall
- CloudKit-based, automatic

### 3.6 - Push notifications

**Pixfin sends two kinds of push: the walk reminders the user scheduled themselves** (§3.15), **and the one trial reminder a free trial's purchase queues** (below). There is no milestone push, no bloom push, no streak nag.

**The tank-completion push was built, shipped, and removed, and the reason is worth keeping.** The intent came from SG *"please notify me when my plant blooms!"* and it read as one of the strongest re-engagement levers available - a tank completes every five to ten days, and a completion the user did not witness is exactly the moment to bring them back. It never worked well enough to keep the promise:

- **It could only ever fire from a backgrounded process.** A completion the user is watching gets the in-scene bloom (§3.7.2) instead, which is correct and is what the notification was *for* - the case nobody sees.
- **And the case nobody sees is mostly the app being dead.** A tank completes off a HealthKit step delivery, which for a terminated app means iOS relaunching it. That relaunch is the one thing iOS is least willing to do: a user force-quit suppresses it, Background App Refresh off suppresses it, a locked device cannot open Health's store at all, and the whole path is capped by a background execution budget. The chain that had to hold - relaunch, arm the observer, read steps, cross the bar, schedule inside the window - is best-effort at every link.
- **It was never observed arriving.** Over the app's whole history 13 completions produced 5 scheduled pushes, and no report of one actually being delivered from a killed app.

**A promise the app cannot keep is worse than no promise**, so the mechanism went rather than the measurement improving. It was removed one release after an authorization gate was added to it - that gate found real over-counting (`UNUserNotificationCenter.add` **succeeds** for an app the user has declined, then displays nothing, so the "scheduled" count was requests added rather than banners shown) and the sharper number only made the case clearer. Nine analytics ids retired with it and the onboarding page that asked for the permission (§3.10); Stack §11 lists them.

**What to be careful of if this is ever revisited.** The obvious re-add is a *scheduled* local notification - one queued ahead of time for when the tank is projected to finish - which needs no background relaunch at all, because the notification daemon owns the request once `add()` returns. That is a genuinely different mechanism and might work. It is not what was removed, and it would need its own permission story, since the tour asks for notifications only for the walk reminder the reader has just set.

**Walk reminders are the reader's own push, and they replaced water reminders in 3.0.0.** They are user-scheduled notifications, the user asks for them explicitly, and the two places that set one are the only ones that request notification permission - §3.15's schedule sheet, which carries the auth card, and onboarding's reminders page, for the reminder the reader has just chosen a time for. They were water reminders until then, and the switch is a straight replacement rather than a second kind: water stopped counting toward anything when water logging was removed (§1), which left a push telling people to drink with nothing in the app behind it, while the thing that does grow the creature had no nudge at all. **Each one speaks for the companion and states the day's goal** (§3.7.3) - *"Time for a walk with Sunny"* over *"4,800 steps today. Next stage by Thursday."*, with the creature's hero art attached - so a reminder is a concrete ask rather than a generic nag. **The name is the title's alone**: said again in the body it filled the banner's two lines twice over and pushed out the number, and a body that never names the creature can be written as noun phrases about the stage, which agree with nothing. Only today's names the next stage; later days' say *"4,800 steps today. Every step counts."* The one onboarding sets states the plan's daily goal, from the answers and then the week. With no goal at all the body is *"Every step you take grows your companion."* **None is sent on a day whose goal is already met.** With no running tank they keep the unnamed words (*"Time for today's walk"*). §3.15 has how they are queued. A schedule set up as water reminders carries over untouched (same file, same times, same switches), and the first launch after the update re-queues it with the walk copy.

- **No per-category toggle.** The Settings notifications row deep-links to iOS Settings (§3.17); reminders stand or fall on the OS permission. With the reader's own reminders and a single trial reminder there is nothing to sort into categories.

**The trial reminder is the second kind, and it can keep the promise the completion push could not**, because it is a scheduled local notification: the notification daemon owns it once added, so nothing has to be running when it comes due. A yearly purchase that starts the free week queues it, whatever the permission, for the reader's walk time two days before the week ends: *"Your free week ends in 2 days"*, naming the last moment a cancellation costs nothing, a day before the end, since Apple charges within the last 24 hours. The special offer's three free days queue one too, a day and a half before they end: *"Your free trial ends in 2 days"* (§3.16). It is taken down at launch once StoreKit says the week will not renew, and a tap opens the tank, as a walk reminder's does: the subscription is managed in Apple's own settings, which its copy names. The paywall's prices page promises it in its timeline, while notifications are on (§3.16).

### 3.7 — Smooth visible progression
- **Source:** SG "stages 3-6 look identical," "10k steps and plant barely changes" (most-cited SG pain)
- **Per-species micro-stages - central creature only (steps-driven):** the `Tank.companion` (which can be a fish OR a non-fish creature - see §3.7.1's species roster) progresses through its species's growth stages (3-7 depending on species per §3.8.1; most fish are 5: `hatchling → fry → juvenile → sub-adult → mature`). **The steps bar carries `stageCount − 1` segments - one per stage transition (`Tank.growthSegmentsPerBar`) - so each segment walked advances the creature one stage and the bar fills exactly when it reaches the terminal stage** (no dead final segment). The creature's **on-screen size is constant across every stage** - progression is read entirely from the per-stage sprite (form, coloration, biological detail), never a size change. The tank holds no other progressing elements; user-placed decor is deferred (per §3.13). Tank progression is creature-only.
- **The terminal stage (`mature` for most fish) completes the tank.** Per-species display names lookup-tabled in §3.7.1 (a fish goes *hatchling → fry → juvenile → sub-adult → mature*; a jellyfish goes *polyp → ephyra → young medusa → sub-adult → medusa*; an octopus goes *paralarva → juvenile → adult* (3 stages, semelparous - no distinct post-adult phase); etc.). The code stores generic stage indices; the UI looks up biology-correct names for the species detail screen (§3.14).
- **Why `stageCount − 1` segments:** stage counts are biologically grounded per species (3-7 per §3.8.1; 5 is the common-fish default). The creature starts at stage 1, so reaching the terminal stage takes exactly `stageCount − 1` transitions - making the bar that many segments means **every segment crossing is a real stage advance and the bar fills precisely when the creature matures**. (An earlier model used `stageCount` segments, which left the creature mature one segment before the bar filled - a dead final segment / off-by-one this removes.) Species therefore differ in *granularity*, never in total effort: a 3-stage octopus gets two big milestones per tank and a 7-stage moray six small ones, against the same step budget. The journey's scenery keeps its own resolution (`Tank.stepsSegmentsPerBar`, the journey's `segmentsPerBar`, 5 for every v1 journey), so the scene moves on a steady rhythm whatever the creature's ladder.
- Always-visible progress indicator: the segmented bar fills **continuously** within a segment, so every walk moves it, while the whole-segment crossings stay the milestone events
- No "stuck plateaus" - every step delivery moves the bar
- **And it travels rather than cuts.** A delivery is a lump - HealthKit writes step samples in batches rather than per step, background delivery is capped at hourly, and a return to the foreground reads a whole walk at once - so the number the bar is handed moves by hundreds or thousands at a time. Drawn straight that lands as a teleport. The bar is instead animated from where it was to where it now is, **linearly**, at a pace set per *growth segment* rather than per step: one segment takes the same 2s whatever the tank ordinal's budget or the species' ladder, and a whole travel spends at least 0.5s moving, so a couple of hundred steps still reads as movement. The count beside the bar is interpolated with it (`SharedUI.AnimatedStepsBarView`), so the number ticks up with the fill instead of jumping to the end of it - **the same view onboarding's meet page draws under the reader's companion**; the shape was worked out on onboarding's first page, which grew a betta on it before its drawn iPhone
  - **There is no ceiling on a travel, and that is a reversal.** There used to be one - 3.5s for the whole bar, so a catch-up could not hold the screen - and it was kept by running every segment faster: the more a walk had earned, the less of it anyone could see, and a full-bar catch-up ran each segment in under a second. A travel now takes as long as its segments do, plus a stage-up at every line it crosses. The longest one there is - a whole budget arriving at once - is the rarest, and the one with the most to show
- **The bar stops at every stage it bought, and waits for the stage-up.** A line the bar crosses is a stage the creature earned, and the creature changing is the payoff of the walk - so the bar fills to the line, **stops**, and holds there while the creature transforms (§3.7.2, ~1.2s), and only sets off again once the transformation has finished. A delivery closing several stages at once plays as a climb, a stage-up, a climb, a stage-up, each with its own moment. It used to be one fill with the stage-ups timed along it and the bar never pausing, so on a long walk the flourishes raced along behind a bar that was already moving on. Nothing about *when the advance is true* changes - progression reports it at the instant the steps land, and the analytics, the widget and the watch snapshot all ride that - only when the tank is drawn changing
  - **The machine is small.** `TankFeature` runs the travel on `StepsBarTravel`: each leg is an effect that animates the bar to its next stop (`stepsBarLegStarted`) and reports its arrival (`stepsBarLegFinished`), and a hold ends on the transformation's own `stageTransitionFinished`, so the stop is exactly as long as the flourish and cannot drift from it. The live count is re-read at every stop and the next leg paced from it, so a delivery landing mid-travel extends the travel at the pace of the distance it now has, and the 0.5s floor is spent once per travel. The pace used to be fixed by the delivery that set a travel off: the `steps-completion` take's climb (Part IV §2) opens on a step or two, and its bar crawled through the 5,000 behind them at a few steps a second, never reaching the stage-up and the completion at the top
  - **The bar also stops, without waiting, at each of the journey's scenery lines**, so the water shifts as the bar passes the point that bought it
- **The creature and the scenery are drawn where the bar is, not where the steps are.** `TankFeature.State.displayedGrowthSegment` and `displayedStepsSegment` are what the scene's sprite, the "Day N · Stage" line and the water's keyframe read, and they only move when the bar reaches a line. They used to read the live count, so a whole walk arriving at once turned the creature into its final stage and the water into the journey's last keyframe in the first frame, while the bar had not crossed the first line - and the stage-ups then played over a creature that had already changed. The recording that reported it: a 1-to-40,000 delivery took a betta from hatchling to mature at once while the bar raced to full in 3.5s, with no stage-up visible anywhere. **Everything that reports the tank rather than draws it** - analytics, the widget, the watch, the share card - keeps reading the live stage
- **Off screen the tank HOLDS rather than cutting, and that is the whole point.** A delivery that lands with the app backgrounded, or with the user on another tab, advances everything that is not drawn on the tank - progression, the widget, the watch, a completion - and leaves the *drawn* tank where the user last saw it: the bar, the creature's stage and the scenery. So the walk taken away from the app is still ahead of the bar when they come back, and the **return is what fills it in**: the two moments that make the tank watchable again (a foreground activation, a switch back to this tab) set the travel off from the held count to the live one. A bar that snapped in the background would already be at its new value by the time anyone looked, and the walk would never be seen as a walk. A travel that is running when the user leaves is halted where it had got to, and the return picks up from there
  - **The hold stops at the tank boundary.** A tank started - or restored - while nobody was looking is not a walk anybody is owed the sight of, so the drawn tank snaps to it. `TankFeature.State.displayedTankID` is what makes that distinguishable from a held value: holding across a backgrounding means the drawn number can outlive the tank it was right about
  - **A stage crossed off screen is owed, not played** (§3.7.2). Progression's advance is queued (`pendingStageAdvances`), and the return's catch-up plays it when the bar reaches its line, stopping there as it would on screen. Its milestone buzz waits with it: a buzz is a claim that something just happened on screen, and the stage-up now happens on screen, at the line. It used to fire when the steps landed, which is exactly when nobody was looking at the tank
  - **A tank that completed off screen is already archived**, so there is no bar to travel back to - the user lands on the celebration, which is right. A completion is only ever held for a travel that is actually running in front of somebody, and one held when the user leaves goes ahead at once
  - **Nothing off screen waits on anything.** The travel, the stage-ups and the held completion are all gated on the tank being watchable, so nothing is left sleeping on an effect iOS is about to suspend
- **Day counter + growth stage** at the top of the home screen — **"Day N · {Stage}"**, e.g. "Day 3 · Juvenile," "Day 10 · Medusa." The stage token is the creature's current localized growth-stage name, read from the same `SharedUI` catalog the Encyclopedia renders, so it changes on every stage transition and gives a temporal anchor plus a real progress signal in one glance. The whole line is a single localized format (`Tank.Mood.Line`) so word order stays per-locale correct. Pattern borrowed from the steps-garden precedent's "Day 1 · Sprouting nicely," but **stage-led rather than mood-led**.
  - **The trailing mood descriptor was specced, built, and then deliberately cut.** v1.0 briefly shipped "Day N · {Stage}, {warm tag}" (a six-step ladder — *sprouting → settling → reef forming → thriving → near completion → complete*), but the full-bleed tank redesign moved this line into the **same top row as the quick-stat pills** (§3.15), where a third clause did not fit. The stage name won because it carries actual progression information and the warm tag was decorative. The ladder's code (`ProgressionBudgets.mood` / `ProgressionMood`) and its six catalog strings were removed once they were confirmed unreferenced — **do not re-add either without re-checking the top row's width budget** — see §3.15: that row now belongs to the creature's name, and this line has the full width of the line beneath it. Which means a third clause no longer overflows into the pills - it wraps this line onto two, costing the chrome a line on every device, so the constraint that killed the tag still holds, just at a different edge.
  - Note the view is still named `MoodLabelView` and the key is still `Tank.Mood.Line`, both inherited from the mood-led design. They render "Day N · {Stage}" and nothing else.
- **One progress bar, and it gates completion.** Walking fills it (per the §3.7.1 ramp); every segment is a stage; the last segment matures the creature and archives the tank in the same step. At the 10k-steps-a-day target pace a first tank completes in about 4 days and a third-or-later one in about 6; at an average ~5k a day, about 8 and 12. How sleep (v1.1) and mindful minutes (v1.2) take part in completion is decided when they are specced - the rule that every metric is another bar that must fill went with water.
- **Metric display** on the home screen tank card: today's walk under the bar (§3.7.3), and the steps bar with its **tank-cumulative** label (*"16,052 / 40,000"* on a user's 1st-ever tank, the denominator from the ordinal ramp in §3.7.1) and the stage in the day line above it (*"Day 3 · Juvenile"*, adapting to the species' biology per the §3.7.1 stage-name table). Today's steps are on the tank itself since 3.0.0, in today's walk, as well as on the Progress tab (§3.19) and the day-N share card (§3.9).

### 3.7.1 — Tank completion semantics

A tank is **completed** when its **steps bar is full** - the bar's terminal segment, which is also the creature's terminal stage transition (the bar carries the species's `stageCount − 1` segments). Walking a tank's budget therefore matures the creature and completes the tank in the same step. Completion is **terminal and one-shot per tank** - the user can't push the bar past full, and surplus steps to a completed tank are discarded (carryover-to-next-tank is a v2 backlog item per §6).

This keeps the gameplay loop simple: one visible bar, and it matters. At the 10k-a-day target pace a first tank completes in about 4 days and a steady-state one in about 6 (the ramp below).

**What happens at the moment of completion** (in this order):

1. The step that lands the bar's **terminal segment** triggers the **in-scene bloom celebration animation** (haptic + visual flourish) on the live tank scene. **Archival waits for the bar to finish travelling first** (§3.7's *travels rather than cuts*) - to reach full, and for the creature's last stage-up to play there - which matters because the completed screen does not draw the bar: archiving on contact takes it off screen mid-fill, and on the delivery that matters - a long walk read as the app opens, closing the last stretch at once - that throws away the whole climb and every stage-up along it, which is the payoff the tank was walked for. Only ever while somebody is watching - a completion held when the user leaves goes ahead at once - and the launch reconcile below is untouched: it has no travel behind it. So the creature matures on the active screen with the full bar beneath it, and the bloom then plays on the completed screen, after that last stage-up rather than over it; a completion found at launch (below) still plays a one-shot bloom reusing the same glow + bubble vocabulary, so completion always has its in-scene flourish.
2. **Nothing is pushed.** A completion detected while the app is backgrounded used to fire a *"Tank complete!"* banner; that push is gone (§3.6 has the reasoning), so the bloom above is the whole payoff and a user who was not watching meets the completed scene when they next open the app. The launch reconcile below is what shows it to them.
3. The completed tank state is **archived to the gallery** with the per-tank stats (days to complete, cumulative metrics) per §3.9. This is also the **canonical completion analytics step** - `tank_archived_to_gallery`, carrying `tank_id` · `tank_ordinal` · `theme` · `species_id` · `journey_id` · `days_to_complete`. The theme / species / days trio is what makes *"does completion rate differ by biome or creature?"* and *"do tanks really take the modelled days?"* answerable at all; without it the finished tank's identity is gone by the time anything else could report it. `progression_tank_completed` fires at the same instant from the child reducer and stays as the progression-side beat - **build funnels on the archival event, not both, or completions double-count.**
4. The lifetime **creatures-raised** count increments by 1 — surfaced on the Gallery lifetime-stats header (§3.9) and the watch snapshot. (It is no longer a Home pill; see §3.15.)
5. The **live tank scene stays mounted** - the mature creature keeps swimming in the now-thriving tank (no flat summary swap). It's framed by a single completed-scene screen: a header ("Tank complete!" + creature name + a species-named subtitle, e.g. *"Your goldfish has fully matured."*), the sustained aquatic celebration aura over the scene, the **per-tank stats grid** (days to complete · total steps, read from the just-archived `GalleryRecord`), a **Share pill** in the top-right pill row (§3.15) rendering the §3.9 portrait card, and a primary **"Start a new tank"** CTA. The whole screen renders over the shared `TankBackgroundView` water scene with over-water glass chrome (`sceneOverlayForegroundStyle` text, a translucent `glassButtonStyle()` CTA). Everything lives on this one screen - there is no separate pushed celebration screen. **No auto-advance.**
6. **First-tank-completion review prompt, the second ask:** the onboarding tour's rating page asks first (§3.10), and this is the one a subscriber meets when their creature grows up. If this is the user's first completed tank AND ≥3 active days have passed since install, fire `AppStore.requestReview(in:)` *after* the gallery save animation completes - don't interrupt the celebration moment - counted as `tank_review_prompt_requested`. Per Stack §15.
7. The user taps **"Start a new tank"** to begin the next-tank flow: the theme → journey → species → naming flow pushes onto the Home navigation stack (per §3.8.1 / Conventions §7.3). The `currentTank` stays in its completed form until the user advances; on app relaunch they land back on this completed-scene screen. Until then they can re-share, browse the gallery, or close the app and resume later.

**Next-tank flow inside `ThemePickerFeature`:**

| Step | Behavior |
|---|---|
| 1. Theme selection | Five theme cards, **none of them preselected** - see §3.8's *Nothing is preselected* for why the seed went and what it cost. **Nothing here is locked**: every card selects for anyone who can see the step. Starting a tank is what needs a subscription, and the gate decides that when Continue moves the flow forward (`PremiumGate.allowsNewTank`), never a card. **Same-theme repetition is allowed** - paid users can pick Tropical Reef twice in a row; no enforced rotation. |
| 2. Species selection | Once a theme is chosen, the user **picks one species from that theme's roster** (not RNG), and **nothing is preselected** - see §3.8's *Nothing is preselected*, which matters most on this step of the three. Rosters vary by theme: 3 species for Freshwater, 7 for Tropical Reef, 7 for Deep Sea, 7 for Satoyama, 8 for Amazon. Each species card shows the sprite + name + a one-line "did you know?" hook from §3.14. **Same-species repetition is allowed.** |
| 3. Creature naming | An empty name field with a suggested pet name greyed out as its placeholder - *"Pip"* for a guppy, *"Spud"* for a sea pig (§3.12). The user types the name (e.g. *"Squirt"*, *"Hank"*, *"Patrick"*). "Start tank" stays live, and tapped with no name raises a line saying what it waits for, as the picker steps' Continue does (§3.8). **One of the two places the colour morph is offered**, the other being the tank's own morph button - see the note below. |
| 4. Tank initialization | On confirm: `currentTank` is replaced with a fresh record (theme, species, companionName, creature at stage 1, day counter = 1, **the steps bar reset to 0** for this tank, `decorPlacements` = `[]` - decor deferred per §3.13). The previous tank's record is appended to the gallery. ThemePicker dismisses; Home tab refreshes to the new tank scene. |

**The colour-morph offer sits on the naming step, as a row and never an interstitial.** Picking one gives the creature about to be raised a real, named genetic variety - **five per species, on the three that have them**: the goldfish (Shubunkin · Sarasa · Tancho · Black Moor · Bubble Eye), the betta (Marble · Cambodian · Nemo · Butterfly · Mustard Gas) and the guppy (Tuxedo · Albino · Red Koi · Japan Blue · Half Black Red).

**It was a $0.99 consumable (`pixfin.morph`) until the hard paywall, and the reversal is worth stating rather than quietly assuming.** The price existed to separate a free user from a subscriber: a subscriber got every morph free, everyone else paid per tank. The hard paywall (§3.16) removed the tier that distinction described - anybody who can open the app has a subscription, or is inside their grace, and grace is documented as *full* access - so the only person the price could still reach was somebody the app had already decided owes nothing. **Not one Buy tap was ever recorded** in the app's history, so nothing measurable was given up. What went with it: the StoreKit product, the price fetch and its retry, the unspent-credit slice that bridged paying at the naming step and the tank being written on confirm, the Ask-to-Buy wait, and the per-tank record of which varieties a tank had paid for. What is left is a chooser.

The rules that make it not a gacha:

- **A guppy's field is half unusable, and the roster is picked from the other half.** What the hobby sells as a guppy "type" is very often a **fin shape** - delta, lyretail, roundtail, fantail, scarf, and the dumbo ear that is pectoral rather than caudal - and every one of those is silhouette, which a morph may not touch for the reason in the pigment-and-pattern rule below. It is the betta's problem again and it takes the same way out. Two further exclusions are this species' own: the canonical guppy sprite is already a busy blue-orange-black **mosaic** with a heavily spotted fan, so Mosaic and Leopard would be proposing the fish that already ships; and fine chain-link barring (Cobra, Snakeskin, Lace, Grass) is mush at the ~40pt the widget and the complication draw a creature at. What is left is blocks and washes, which is exactly what the five are.
- **Chosen, never rolled**, and the reader sees the exact terminal-stage sprite before confirming. No tiers, no stars, no "Legendary" (§4). With more than one on offer the sheet carries a selector strip; a species with only one shows no selector, because a picker of one is furniture.
- **Being free is not the same as being chosen.** The tank carries a morph only when the user explicitly picked one in the sheet. Somebody who never opens it gets the canonical creature.
- **At the naming step, choosing a morph starts the tank.** The sheet's CTA there reads *"Raise this one"*, which is a start action rather than a selection, so the flow ends on it. The alternative, and the first cut, handed the reader back to the naming screen where the row now read *"Included"* above a Start tank button - a receipt asking to be confirmed by somebody who had just answered the question. One button landing on two different outcomes is exactly what stops a control being predictable. The one thing it costs is the name, since the field opens empty and the sheet can be opened before anything is typed - which is why it runs *through* the naming step's own confirm rather than around it. The guard that refuses a blank name refuses this too: the morph stays recorded, the step raises its line, and the keyboard comes back up for the name; and the screen's own subtitle already promises a rename any time before the tank completes.
- **Pigment and pattern only.** A morph shares its species' body, fins, pose and on-screen size exactly - §3.7 has the user read growth stage from *form* at a constant size, so a silhouette that changed with the morph would corrupt the one signal the sprite carries. This is why the betta's five are all patterns - Marble, Cambodian, Nemo, Butterfly and Mustard Gas - rather than any of the far better-known finnage varieties (halfmoon, crowntail, plakat, doubletail, veiltail), every one of which changes the outline. Roughly half of what the hobby calls a "betta type" is a tail shape, so that half of the field is unusable here by construction, and the roster is picked from the pattern half.
- **The morph develops across the stages** - near-indistinguishable at hatchling, unmistakable at the terminal stage. Biologically true (goldfish are born bronze and "turn"), and it makes the choice a slow reveal rather than an instant swap.
- **Tank-scoped and permanent.** It freezes into the `GalleryRecord` at archival, so the creature is commissioned rather than skinned.
- **Free to anyone who can open the app.** Nothing is charged, so the row's trailing slot is empty - it once held a price, and before that the word *"Included"*, and both told the reader something the chevron did not. **Don't put a label back in that slot.**
- **Three species in v1**, all of them Freshwater, so every tank started on a free-tier creature carries an offer - and a choice within it. Extending it to all 32 species is not a bundle feature: at roughly 620KB per growth stage it would be a second art catalog and an on-demand-resources project.
- **Changeable right up until the tank completes**, from a **morph button** on the tank's bottom row, just above the steps bar. The offer used to live only on the naming step, and the arithmetic there is what killed it: that step opens once per tank, a real tank runs about **fifteen days**, and a mis-tapped Confirm cost two weeks with no way back. *(While a morph cost $0.99 the rule was that a payment bought one variety rather than the tank's set, so `Tank.purchasedMorphs` recorded which the tank had paid for and the sheet priced per selection, its CTA flipping between Apply and Buy as the strip moved. That map is retired along with the price; every selection is one tap.)*
  - **"Mid-tank abandonment is forbidden" is a different rule and does not govern this.** A tank cannot be *discarded* and rerolled; it has always been *editable* - the creature-detail sheet writes `companionName` to a live tank. A morph is pigment, so applying one to a swimming creature is a field write plus a sprite swap. It freezes at archival, exactly as the name does.
  - **It is a picture and nothing else: a 56pt clear-glass circle carrying the hero of the creature in the tank** - a 56pt target sized for the thumb. Never a price - one that never changes carries no information after the first look, and a permanent tag on a screen opened dozens of times a day reframes the tank as a shop; the sheet is where a price is a decision rather than a standing demand. **The art is the creature actually in the tank** - the morph it is wearing, or the species' own hero on a canonical tank - read off the same `Tank.variantID` the scene draws its sprite from. It was the *alternative* first (the worn morph, else the first variety on offer), on the reasoning that the tank already draws the creature at full size, so a second picture of it says nothing. What that cost was a button describing a fish the user was not looking at: a plain goldfish sat under a Shubunkin, which reads as the creature being one - the objection that already moved the sheet's opening selection onto the worn morph, one layer out. It is the **hero** rather than a growth-stage sprite for a shape reason: a fish in profile is roughly 3:1, so fitting one in a circle leaves a thin band of colour and a lot of empty glass, and colour is the whole thing being sold.
    - **`morph_button_tapped` reports the morph the creature is WEARING, and nothing at all on a canonical tank** - which is also exactly what the button draws, so the property names the art. The two parted company while the art was the alternative: it fell back to the first variety on a canonical tank, and reporting *that* made one global property name mean two things on a single event - a device log carried `shubunkin` for a creature wearing shubunkin and `shubunkin` again, a few taps later, for one wearing nothing, with nothing on either event to tell them apart. The fallback was always the catalog's first entry, so every canonical tap in the app piled onto whichever variety happens to lead its species - which is precisely the breakdown the property is there to support. **Absent is the signal**, on the rule `morph_applied` and the strip's way-back already keep, and it costs nothing: a canonical tank's button draws no variety either. **It now always agrees with the `morph_offer_opened` it seats a beat later, and rows recorded before the way back went unconditional do not** - see that change below. They used to part company on a tank that had never owned a morph: with no way back on its strip the sheet opened on the first variety while this reported nothing, which is exactly what a fresh tank's first tap recorded, so a join across the change has to allow for it. **It carries `tank_id` and `tank_ordinal` too**, which the rest of the funnel between it and `morph_applied` does not - and that is a different thing rather than the same omission, because `morph_offer_opened` and its siblings come from the sheet, a leaf that knows a species and an entry point and deliberately nothing about tanks, while this event is emitted from Tank with one already in hand. Without them the tank surface had a terminal step that splits by ordinal and a denominator that did not, which is precisely the comparison the button exists to settle: a tank runs about a fortnight, and the naming step's own head has carried the ordinal from the start.
    - **The naming step's head keeps the same rule, more strictly: `morph_offer_viewed` carries no `variant_id` at all.** It fires on that step's first load, before anything can have been chosen, so the only variety it could ever name was the row's preview - the species' first, by construction. It carried exactly that until a device log showed what it cost: every naming impression in the app piled onto the variety that leads its species, a per-variety read of the funnel showed that one offered and the other four never, and nothing on the event said more than `species_id` already did.
  - **It was a labelled capsule reading "Colors" first, and dropping the word is a real risk taken deliberately.** Three times now this app has found an unlabelled control to be one nobody uses - the creature long-press, the reminders bell, the Encyclopedia's browse row - and this control exists because the naming step was a fourth. What decided it the other way is that the screen around the button is not silent (the creature's name, the day-and-stage line and both bar labels sit within a thumb's reach) and that a morph's pitch is a picture, which a 28pt sprite beside a word could not carry and a 56pt circle can. **If the tank surface's share of `morph_entry_point` comes back at nothing, the label is the first thing to put back** - the strings are one commit back in the catalog.
  - **The way back off a morph is the selector's first entry, and it is there over any tank.** A morph exists to be *changed* mid-tank, so being unable to change it back to the creature you started with left a mis-tapped confirm costing the rest of a fortnight-long tank - the same no-undo the button itself was built to remove, one step in. The species' own colouring therefore leads the strip, drawn like any other choice, on every surface where a creature already exists. It is **not** offered at the naming step: nothing has been raised, so the entry would be an option to keep what you have, and the dismiss button underneath already says that in words.
    - **The condition used to be narrower and has been widened**, which is worth recording because the old one reads sensible. While a morph cost money the entry appeared only once the tank was *wearing* one or had *bought* one - both halves load-bearing, since applied-alone stranded a free user who had reverted and owned-alone stranded a subscriber, who was charged nothing and so recorded no purchase. Both halves were ways of asking "has this tank ever had a morph", and they were asked because a reverted morph had to stay free to put back on. With nothing to charge there is nothing to remember, and the sheet can simply open on what the creature is actually wearing - including nothing.
    - **The visible gain is a fresh tank's first open.** It used to have no way back on its strip, so the sheet opened on a variety the creature was not in - the same "describes a fish the user is not looking at" failure the opening-selection rule below exists to prevent, arriving through the one door it left open.
    - **On that entry the sheet fills every slot a morph fills, so moving along the strip changes the words and nothing else.** It shipped the other way first - no origin line, no facts - on the reasoning that both describe where a *cultivated variety* came from, which is true and cost more than it bought: the whole sheet collapsed upward on the one entry whose entire job is to be compared against its neighbours, and a colour cannot be compared while everything around it is moving. The provenance line becomes the species' **scientific name**, which is the analogous statement about the animal rather than about a variety of it (italic rather than the morphs' uppercase, since a binomial is set italic and every other screen in the app already draws this one that way). The three facts become the three things somebody hovering over the way back actually wants settled - **nothing is lost**, what the species itself looks like, and that the colours stay changeable until the tank completes. Two of the three were about money while a morph cost some (*"nothing is charged"*, *"a morph you have bought stays bought"*); the middle slot is now the wild animal against the cultivated varieties, which is the Encyclopedia's register used to say something the Encyclopedia does not.
    - **The creature's band is pinned to a fixed height here, as it is on every other hero surface.** It was the only one left unpinned, so the artwork took whatever height its own aspect and resolution cap gave it and pushed the strip, the copy, the facts and both buttons up and down under it. That is worst on placeholder morph art, which is generated at a fraction of the canonical sprite's width and so draws far smaller - but it is not only a placeholder problem, because two growth stages of one species differ in aspect too.
    - **`morph_reverted` is its own event**, carrying the morph that came off. `morph_applied` is the funnel's terminal step, and a change of mind is not a completion of it - folding the two together would inflate that funnel every time somebody changed their colour back. Otherwise it carries `morph_applied`'s payload, built in one place, so the two read against each other.
    - **Both carry `is_premium`, which is the COHORT rather than a statement about payment.** Nothing on this sheet is charged for either tier, so under the hard paywall a `false` is somebody inside their grace seeing out a tank they were already running - the one population worth splitting these by while it drains. It rides the funnel heads for the same reason, so an apply rate splits the same way on both sides. Rows recorded before the morph became free read it as "was this paid for", which is what it meant then.
  - **The sheet opens on the morph the creature is already wearing**, and its CTA and dismiss copy switch register there: at the naming step nothing has been raised yet, so "Raise this one" / "Keep the standard look" are literal; on a running tank the creature is days old, so it is "Use this look" / "Not now". Opening on the first catalog entry instead describes a fish the user is not looking at, and the CTA then re-applies the wrong variety. This is why the way back has to be on the strip over any tank - it is the entry a canonical creature opens on.
  - **The VoiceOver label is now the only thing naming this control in words**, so it carries both what the button does and, once the creature is wearing one, which morph that is - *"Shubunkin. Change this creature's colors"*, against *"Colors. See other looks for this creature"* on a canonical tank. That was true before the word went too: a control that renamed itself to the variety would stop being predictable, and "Shubunkin" says what the fish *is* rather than what the button *does*.
  - **Not beside the creature and not a quick-stat pill**, both of which were drawn first. A control floating mid-water has nothing anchoring it and competes with the creature for the same space; and a pill cannot carry the pitch - a sprite at 16pt is mush, where the point of a morph is a picture. (§3.15's row has since taken a sixth circle for the Premium crown, so the width alone was never the argument: that one costs the same 48 of arrangement A's 77pt slack and buys a glyph, which is all a crown needs to be.) **It sits at the row's right end**, in the corner the water button held; it sat at the left end while the two shared the row.
  - **Every event in the funnel carries `morph_entry_point`** (`creature_naming` / `tank` / `encyclopedia`). The whole reason the tank button exists is the guess that it converts better than a screen opened once a fortnight, and one merged count cannot report that. The third value is the variety's encyclopedia entry (§3.14), which routes to the Home tab and opens this sheet over the tank it finds there - a *reading* surface reached from another tab, so whether reading about a morph makes anyone put it on their creature is its own question again.
    - **Including the three heads, where it is constant.** `morph_offer_viewed` (the naming step's row), `morph_button_tapped` (the tank) and `encyclopedia_wear_morph_tapped` are each emitted from exactly one surface, so the value never varies within any of them - which is precisely why they were the three events that went without it. They are also the **denominators** every attributed event downstream is read against, so without it a per-surface tap-through or conversion rate had a numerator naming its surface and a denominator that did not, computable only by somebody who already knew which feature file emits which event. That is the hidden mapping the property exists to remove, and the same argument `presentation` rides the whole `paywall_*` funnel under (§3.16). **A constant is not a reason to drop a property on a funnel head.**
    - **It used to ride the paywall too**, beside `variant_id`, when the sheet's "premium makes every morph free" line opened one - `entry_point: morph_offer` was one value whichever of the three sheets sent the user, so without this the subscriptions each surface sold were a single count. That line went with every other in-app paywall route (§3.16), so the property now appears only on morph events.
    - **The type moved down to `Models` to make that possible.** `MorphOfferEntryPoint` lived beside the sheet it configures, in the `MorphOffer` target - and only one of the three heads links that target, so the other two could have named their own surface only as a bare string, which is the stringly-typed duplicate of an enum that drifts the day a fourth surface is added. `Models` is the one target all three already depend on. Same reasoning that put `PaywallStatsCard` beside `PaywallEntryPoint` rather than in `Stats`, while a locked Stats card still opened the paywall: a surface can only report a gate spelled in vocabulary it owns.
    - **`morph_offer_opened` double-counted the naming step, and the split is exactly what made it visible.** Opened from there the sheet is attached to Tank while the naming screen is pushed above it, so its content is built twice and the view's once-per-identity `.onLoad` fires twice with it - a device log shows the event and its `$screen` arriving in pairs with nothing between them, against exactly one apiece from the tank's own button. Guarded in the reducer now (`MorphOfferFeature.didLoad`), the same shape and the same route as `PaywallFeature`'s, which found it first. It is worth stating rather than quietly fixing: the surface whose conversion rate this property exists to compare is the one whose denominator was doubled, so **anything read from before the guard understates the naming step's conversion by about half**.
  - **`morph_variant_selected` records every move of the selector strip**, carrying the variety it moved *to*. Without it the funnel saw exactly two morphs per sheet - the one it opened on and the one that was bought - so every variety weighed in between was invisible, and a sheet browsed end to end and then closed reported interest in nothing at all. That is most opens, since comparing varieties is the strip's entire job. Three things about reading it. **It has to be read against `morph_offer_opened`'s own `variant_id`, never alone**: the opening entry is on screen without a tap, so it is systematically under-counted here while every other variety can only arrive by one. **A re-tap of the entry already ringed records nothing** - the reducer writes the same value, so counting it would inflate a per-variety breakdown with taps that changed no selection, and the ringed thumbnail is the largest target on the strip. And **the way back off a morph carries no `variant_id` at all** rather than a blank one, on the same rule the rest of the funnel keeps: an empty string would read as its own variety in a breakdown.
- **Nothing is offered that cannot be drawn.** The offer is gated at runtime on every one of that species' stage sprites resolving, so the morph catalog can ship ahead of its art and the art delivery turns the offer on by itself.
- **Ask to Buy is gone with the price**, and it is the part of the old design most likely to be re-derived wrongly. A purchase needing a parent's approval returned pending, the user proceeded canonical, and the credit landed on their *next* tank - blocking the confirm instead would have been the bug, since a morph arriving after a tank has started is unusable for that tank's whole life. Under the hard paywall that rationale had already stopped holding: nobody who can be charged can start a next tank, because starting one requires a subscription.

**Bar-reset semantics:**

- **The steps bar resets to 0 on each new tank.** HealthSync anchors its step query at the active tank's `startedAt` (§3.3), so `currentLifetimeSteps` counts the steps *since this tank began* and the bar reads `stepsSinceStart / stepsBudget(forTankOrdinal:)` - 0 / *<their tank's budget>* on day 1 of every tank, whatever the user walked before. The denominator comes from the ramp below (40,000 for tank #1, 50,000 for #2, 60,000 for #3+). `Tank.tankStartStepsSnapshot` is kept at 0: it once held a since-midnight or lifetime baseline to subtract, and launch zeroes any old tank that still carries one.
- **Lifetime counters never reset:** lifetime steps (HealthKit-owned), the "Days active" count (shown on the gallery header, §3.9), and the gallery header's lifetime "Creatures raised" + "Steps" totals (§3.9). Those drive long-tail stats; the per-tank bar drives the current tank's completion.

**The creature's stage is exactly the steps behind it, in both directions.** The stage on screen is the bar's growth segment, clamped to the species' ladder and nothing else. **This reverses the rule that held from 2.2.0 through 2.3.0** - *the creature's stage never goes backwards* - so it is worth stating as a reversal rather than as a fact.

- **There used to be a floor.** `Tank.highestStageIndexReached` was persisted on the tank, raised on every stage a creature reached, and the drawn stage was the higher of it and the derived one - so a creature that had matured stayed matured. It shipped 2026-09-05, before 2.2.0, back when a bar could move down as well as up. It is gone, and a tank persisted with the key has it ignored on decode and dropped on the next save.
- **What that costs, and it is real.** A HealthKit step count *can* come down - a user deletes samples in the Health app, or a source revises its history - and the creature now follows it down. That is in tension with §5 principle 1 (*never punish the user*) and with the gallery precedent, where a collected species never un-collects itself (§3.9); it is accepted because a creature drawn ahead of its own bar was the more confusing of the two, and because the case is rare.
- **Crossing memory, not the stage, is what stops a round trip reading as growth.** `ProgressionFeature.lastStageIndex` only ever rises within a tank, so walking back up stages the creature already passed emits no second `creature_advanced`, plays no second flourish and fires no second haptic. The sprite moves; the *events* do not repeat.
- **The one place that needed a fix is a CloudKit restore.** A restored tank is seated before HealthKit re-anchors, so the step count is still the new device's - zero - and crossing memory would arm at stage 0. The re-anchored observer's first delivery would then replay every stage the restored creature already had as a fresh advance. `ProgressionFeature.restoredFromCloud` marks that delivery as the restore catching up, so it re-arms instead of advancing.
- **A consequence worth knowing: the bar and the caption can no longer disagree.** A segment crossing **is** a stage transition in both directions, so `tank_viewed`'s `creature_stage_index` and `steps_segment` now report the same number. They are still carried as a pair, because `steps_segment` is what says which bar was read - the journey paces its scenery on its own resolution (Stack §11).

**Numerical tuning:**

| Question | Value | Notes |
|---|---|---|
| **Steps targets - ramped by tank ordinal** | **see ramp table below** *(locked in - same per ordinal across every theme + species; ordinal-based, not theme-based)* | First tank is intentionally easier so the user reaches their first "tank complete" celebration quickly - strong onboarding hook, faster creature-attachment loop. Second tank steps up. Third+ settles into the steady state. The ramp is **never punitive** - it's pro-onboarding, and makes the average-step user (~5k/day, not the 10k/day target hitter) reach their first tank completion in a reasonable timeframe. Themes/species do **not** affect the targets - Tropical Reef isn't harder than Freshwater; Deep Sea isn't easier. Variety is via visuals and species - never via grind. Revisit the budgets against real completion times (`tank_archived_to_gallery`'s `days_to_complete`). |

**Ramp table:**

| Tank ordinal | Steps target | Days at 10k steps/day | Days at ~5k steps/day |
|---|---|---|---|
| **1st tank** | **40,000** | **~4** | ~8 |
| **2nd tank** | **50,000** | **~5** | ~10 |
| **3rd+ tank** | **60,000** | **~6** | ~12 |

**Growth thresholds** depend on the species: the bar has `stageCount − 1` segments, so segment `k` lights at `stepsTarget × k / (stageCount − 1)` and the bar fills exactly as the creature reaches its terminal stage. Worked examples on **tank #1 (40,000 steps)**:

- **5-stage species** (goldfish/betta/most fish → 4 segments): **10k / 20k / 30k / 40k**.
- **4-stage guppy / squid / reef shark** (3 segments): **~13.3k / ~26.7k / 40k**.
- **3-stage gulper eel / octopus** (2 segments): **20k / 40k**.
- **6-stage jellyfish / mantis shrimp** (5 segments): **8k / 16k / 24k / 32k / 40k**.
- **7-stage moray** (6 segments): every **~6.7k** - the densest cadence in the catalog.

The journey's scenery advances on its own five-segment rhythm (`stepsTarget × k / 5`), independent of the creature's ladder.

**Haptics: one pair, both milestones.** A stage advance is a single `.heavy` impact; completion is that same `.heavy` hit under a `.success` notification pattern - the milestone plus a payoff, which is the haptic form of the bloom reusing the stage flourish at higher intensity (§3.7.2). Keep any new cue derivable from that pair rather than a fresh judgement.

Total effort is the per-ordinal step budget regardless of species - only the segment **granularity** differs. The 2nd-tank fractional thresholds are handled by integer arithmetic; no special UI needed.

**v1.0 species roster** (the user picks one species per tank per §3.7.1's next-tank flow):

| Theme | Species (count) | Notes |
|---|---|---|
| **Freshwater** (free) | goldfish, betta, guppy *(3 species, all fish)* | Classic freshwater aquarium inhabitants. All five-stage progression is *hatchling → fry → juvenile → sub-adult → mature*. |
| **Tropical Reef** (paid) | clownfish, blue tang, seahorse, snowflake moray, octopus, peacock mantis shrimp, blacktip reef shark *(7 species — 5 fish + 2 invertebrates)* | The marine roster widens here. Octopus stages use creature-appropriate biology (see stage-name table below); seahorse, despite its unusual upright posture, follows the standard 5-stage fish ladder; snowflake moray is the longest-lived in the marine catalog at 7 distinct visible stages. See §3.7.1's *Tropical Reef additions* note below for the two later entries and the bar-density argument that picked them. **The angelfish is not here: it moved to Amazon** — see the note under that row. |
| **Deep Sea** (paid) | anglerfish, viperfish, gulper eel, jellyfish, giant squid, sea pig, blobfish *(7 species - 4 fish + 3 invertebrates)* | Deep-sea wonder species; jellyfish, giant squid and the sea pig extend beyond fish biology. See §3.7.1's *Deep Sea additions* note below for the two later entries and the tone argument that picked them - this roster shipped as three toothy predators and needed the opposite. |
| **Satoyama 里山** (paid) | freshwater crab, medaka, Japanese pond turtle, rosy bitterling, koi, genji firefly, Japanese giant salamander *(7 species — 3 fish + a crustacean, a reptile, an insect, an amphibian)* | Pixfin's first **non-ocean** theme, and its most taxonomically varied — five animal classes against every other theme's one or two. See §3.7.1's *Satoyama roster* note below for the per-species biology, the two deliberate departures (koi's hobby vocabulary; the firefly leaving the water), and why the roster holds exactly one brown species. |
| **Amazon River** (paid) | angelfish, river stingray, Amazon river dolphin, red-bellied piranha, electric eel, silver arowana, arapaima, mimic poison frog *(8 species — 5 fish + a ray, a mammal, an amphibian)* | The **largest roster in the app**, the second non-ocean theme, and the only one holding a mammal. See §3.7.1's *Amazon roster* note below. The angelfish's presence is a **biology correction, not a reshuffle**: *Pterophyllum scalare* is a South American cichlid that shares a common name with the saltwater angelfishes and nothing else — the Encyclopedia entry already said so while the catalog filed it under Tropical Reef. Only its `theme` changed; the id, the ladder and every shipped sprite, hero, photo and localized string are untouched, which is what makes an already-archived reef angelfish keep rendering. |

**Total species count:** 32 (3 free + 29 paid). Paid users get **nearly 10× the species variety** of free users, plus access to eight non-fish classes (cnidarians = jellyfish; cephalopods = octopus + giant squid; the malacostracans, Satoyama's crab and the reef's mantis shrimp; Satoyama's testudine turtle, insect and amphibian; and the elasmobranchs, Amazon's ray and the reef's shark, alongside that theme's cetacean mammal and anuran frog; and the holothurian, Deep Sea's sea pig, which is the app's only echinoderm).

**Per-species stage-name display (representative 5 stages shown; several species have 3, 4, 6 or 7 actual lifecycle stages per the per-species growth tables — see §3.8.1):**

| Species | Stage 1 | Stage 2 | Stage 3 | Stage 4 | Stage 5 (mature) |
|---|---|---|---|---|---|
| **Fish** (goldfish, betta, guppy, clownfish, blue tang, angelfish, anglerfish, viperfish, gulper eel, seahorse) | hatchling | fry | juvenile | sub-adult | mature |
| **Sea pig** | auricularia | doliolaria | pentactula | juvenile | adult |
| **Blobfish** *(4-stage)* | hatchling | juvenile | sub-adult | adult | — |
| **Octopus** *(3-stage)* | paralarva | juvenile | adult | — | — |
| **Jellyfish** | polyp | ephyra | young medusa | sub-adult medusa | medusa |
| **Giant squid** | paralarva | juvenile | sub-adult | adult | mature |
| **Snowflake moray** *(7-stage)* | leptocephalus | transparent | pigmented | juvenile | mature |
| **Peacock mantis shrimp** *(6-stage)* | pseudozoea | erichthus | post-larva | juvenile | sub-adult → adult |
| **Blacktip reef shark** *(4-stage)* | pup | juvenile | sub-adult | adult | — |
| **Freshwater crab** *(3-stage)* | hatchling | juvenile | adult | — | — |
| **Medaka** *(4-stage)* | hatchling | fry | juvenile | adult | — |
| **Japanese pond turtle** *(4-stage)* | hatchling | juvenile | sub-adult | adult | — |
| **Rosy bitterling** | mussel embryo | fry | juvenile | sub-adult | mature |
| **Koi** | hatchling | chigyo | tosai | nisai | sansai |
| **Genji firefly** | egg | larva | late instar | pupa | adult |
| **Japanese giant salamander** *(7-stage)* | gilled larva | late larva | metamorph | juvenile | adult |
| **River stingray** *(3-stage)* | pup | juvenile | adult | — | — |
| **Amazon river dolphin** *(4-stage)* | calf | juvenile | sub-adult | adult | — |
| **Red-bellied piranha** | hatchling | fry | juvenile | sub-adult | mature |
| **Electric eel** | hatchling | larva | juvenile | sub-adult | adult |
| **Silver arowana** | yolk-sac fry | fry | juvenile | sub-adult | adult |
| **Arapaima** *(6-stage)* | hatchling | head-gland larva | fingerling | juvenile | adult |
| **Mimic poison frog** *(6-stage)* | egg | tadpole | hind-limb tadpole | four-limb tadpole | adult |

**Two Amazon ladders end on `adult` where the generic fish series ends on `mature`, and the difference is meant.** *Mature* says "grown to breeding size and still the same animal", which is right for a goldfish and undersells a last transition that changes the body plan — an arowana that has absorbed its yolk sac, an eel whose electric organ has finished developing. Don't normalise them.

**Tropical Reef additions — why these two, and what they fix.** The reef shipped as four fish and a cephalopod: the narrowest paid roster in the app, against Satoyama's five animal classes and Amazon's four. It also held stage counts 3 / 5 / 5 / 5 / 7, so two of the five bar densities the app supports were cadences a reef player never met. The two later entries were picked to close both gaps at once.

| Species | Scientific name | Stages | Ladder | Why this shape |
|---|---|---|---|---|
| **peacock mantis shrimp** | *Odontodactylus scyllarus* | **6** | **pseudozoea → erichthus** → post-larva → juvenile → sub-adult → adult | The two larval names are the textbook pair for this animal, not a split invented to reach six: stomatopod larvae fall into antizoea or pseudozoea types, which develop into erichthus or alima larvae, and *Odontodactylus* is a gonodactyloid. Both phases are planktonic, transparent and enormous-eyed, and the raptorial club develops visibly across them, which is the through-line a sprite can draw. Same move the moray's opening `leptocephalus` makes — though note the moray's next two **ids** (`glass-eel`, `elver`) are borrowed *Anguillidae* terms and are the one place the catalog's ids and display names deliberately disagree; see the stage-count paragraph below. |
| **blacktip reef shark** | *Carcharhinus melanopterus* | **4** | pup → juvenile → sub-adult → adult | Placental viviparity, so no egg and no larva: a pup arrives as a complete miniature, the same shape of ladder the river stingray has. One stage longer than the ray's because the animal takes four to five years to mature and the sub-adult is really drawable — the fins lengthen and the black tips sharpen against the pale band under them well before it is grown. |

**Together they take the reef to 3 / 4 / 5 / 5 / 5 / 6 / 7 — every density the app ships, in one roster.** No other theme covers all five: Deep Sea and Amazon each miss 7, Satoyama misses 6, Freshwater holds only 4 and 5. That is asserted in `TropicalReefCatalogTests` rather than left here, because a stage-count edit anywhere in the roster costs it silently - and the assertion is two-sided, so a *seventh* stage added to any other theme fails it too. Deep Sea's own two later additions were held off seven for exactly that reason, and `DeepSeaCatalogTests` writes the constraint down on that side as well rather than letting it fail only over here.

**Both terminate on `adult` rather than `mature`, on the Amazon precedent** — the last transition finishes the mantis shrimp's club and its adult coloration, and the shark's fins. Don't normalise them.

**The shark's `pup` reuses the ray's stage id but not its localization key, and that divergence is deliberate.** It was the first place in the catalog where `GrowthStage.<id>` does not name the key; the genji firefly's `larva` became the second (Stack §3.3). Five locales have a genuinely generic word for a live-born young (en *Pup*, es *Cría*, fr *Petit*, it *Cucciolo*, pt *Filhote*) and four do not, so they name the animal instead: German *Jungrochen*, Japanese 稚エイ, Chinese 幼鳐 all say **young ray**. Pointing a shark at `GrowthStage.Pup` would therefore misname it in four of the nine catalogs while looking correct to anyone reading only English. Generalizing the ray's translations to *young animal* is worse — it degrades five correct strings to serve one species. The id stays `pup` because it is also the sprite-asset suffix and is already namespaced by the species (`blacktip-reef-shark-pup`).

**The shark's `fish.fill` fallback is honest rather than a compromise**, since it *is* a fish - unlike the river dolphin wearing the same glyph - and the mantis shrimp's is `ant.fill`, following the freshwater crab: an arthropod glyph for an arthropod, which is as close as the symbol set gets. Both ship real art now, so neither glyph renders. **Neither adds a new animal class** - a stomatopod is Malacostraca like Satoyama's crab, a requiem shark is an elasmobranch like Amazon's ray - so the seven-non-fish-classes count above is unchanged. What they add is the reef's *own* first crustacean and first cartilaginous fish, on a roster that had neither.

**Both now ship complete art** - every mantis-shrimp and shark growth stage resolves to a dedicated sprite, plus a hero card and an encyclopedia photo each, as every species in the catalog now does (Stack §5.3.1). It mattered most here because the reef is the theme that fronts the paywall.

**Deep Sea additions - why these two, and what they fix.** Deep Sea shipped as three toothy predators, a jellyfish and a squid. On the paywall's wall of creatures (§3.16) that reads as a monster cabinet rather than a set of creatures anyone wants to raise, which is the wrong pitch for an app whose whole framing is calm. It was also the narrowest paid roster left in the app after the reef's additions - two animal classes beside the fishes, against Satoyama's five and Amazon's four - and two of its five species, the anglerfish and the viperfish, rendered the *identical* ladder. The two later entries were picked as counter-programming: the biome's two most-recognised charming animals, neither of them a fourth set of teeth.

| Species | Scientific name | Stages | Ladder | Why this shape |
|---|---|---|---|---|
| **sea pig** | *Scotoplanes globosa* | **5** | **auricularia → doliolaria → pentactula** → juvenile → adult | The three larval names are the textbook echinoderm sequence, and each is a different animal to draw: a transparent bilateral larva wrapped in one convoluted ciliated band, then a barrel with that band rearranged into three to five transverse rings, then the settling form that puts out its first five feeding tentacles. It is the most dramatic ladder in the catalog - a plankton speck becomes a pink animal on legs - and the one carrying the largest caveat, which has a specific shape: *Scotoplanes* development has never been observed directly, and the particular risk is lecithotrophy, since a yolk-fed holothurian larva can skip the auricularia outright and deep-sea species commonly do. Stage 1 is the part most likely to be wrong; it stays because nobody has observed the alternative either. |
| **blobfish** | *Psychrolutes marcidus* | **4** | hatchling → juvenile → sub-adult → adult | Psychrolutids guard benthic egg nests; what happens after they hatch is undocumented at 1,000 m. So the ladder is coarse on purpose rather than borrowing the pelagic larval phase its shallow-water cottoid relatives have - reaching five with a speculative `larva` would also have made it the *third* species in this theme on `larvalFishStages`. What the four sprites draw is the gelatinisation: a firm little sculpin becomes a low-density, loose-skinned drifter with barely any muscle in it. |

**Both terminate on `adult`**, matching their two short-laddered neighbours (the gulper eel and the giant squid) rather than the generic fish series' `mature`. **Neither is seven stages, and that is a constraint rather than an accident** - see the reef note above.

**The sea pig is the app's first echinoderm**, an eighth non-fish class and the theme's first animal that is neither fish, cnidarian nor cephalopod. Its `oval.fill` fallback glyph follows the octopus's `circle.hexagongrid.fill` and the river stingray's `diamond.fill`: a shape standing in for a creature, which is as close as the symbol set gets to a plump barrel on stilts. **It walks rather than swims**, which is fine on the precedent of the freshwater crab, the pond turtle and the giant salamander - and `marine-snow` is the journey it belongs in, since marine snow is literally what it eats.

**The blobfish's sprites draw the living animal, not the photograph, and the mismatch is the point.** At 600–1,200 m, under sixty to a hundred and twenty atmospheres, it is an unremarkable big-headed sculpin with firm skin and proper fins; the melted pink thing everyone has seen is what decompression does to one in a trawl net. **And that photograph is not even this species** - the animal in it is *Psychrolutes microporos*, netted on the Norfolk Ridge between New Caledonia and New Zealand in 2003, which turns the correction into two layers rather than one. Drawing the meme instead would break the §3.14 rule that species are biologically accurate, so both layers are the encyclopedia entry's job - the same move the mantis shrimp's third fact makes about colour vision. The risk this accepts is real and worth stating: a user may pick it expecting the blob. The mitigation is that the living animal is genuinely distinctive (droopy, loose-skinned, enormous-headed) and the app's art is 2D cartoon rather than a field guide. `fish.fill` is honest here rather than a compromise.

**Both now ship complete art**: nine stage sprites between them, plus a hero card and an encyclopedia photo each. No species in the catalog renders a placeholder any more (Stack §5.3.1).

**Satoyama roster — per-species biology.** Every ladder below is the species's real lifecycle, checked to the same standard as the original fourteen. Seven distinct silhouettes (radial crab · slim minnow · domed turtle · rounded oval · torpedo · glowing larva → winged insect · four-legged amphibian), and exactly **one brown species** — the salamander — so the roster never reads as a row of the same animal.

| Species | Scientific name | Stages | Ladder | Why this shape |
|---|---|---|---|---|
| **freshwater crab** | *Geothelphusa dehaani* | 3 | hatchling → juvenile → adult | The hook is what's **missing**: unlike almost every other crab it develops **directly**, with no planktonic zoea or megalopa — it hatches as a miniature crab. Three stages is the honest encoding of that, not a shortcut. |
| **medaka** | *Oryzias latipes* | 4 | hatchling → fry → juvenile → adult | Matures in two to three months, so the juvenile→adult step isn't visually subdivided and there's no sub-adult phase to draw. Once in every rice paddy in Japan; its collapse with agricultural modernization is the theme's thesis statement, and it belongs in the encyclopedia prose rather than the status badge. |
| **Japanese pond turtle** | *Mauremys japonica* | 4 | hatchling → juvenile → sub-adult → adult | The standard herpetological ladder, and the only reptile in the app. |
| **rosy bitterling** | *Rhodeus ocellatus* | 5 | **mussel embryo** → fry → juvenile → sub-adult → mature | Stage 1 is the species' single most remarkable fact, not decoration: bitterlings spawn **inside the gill chamber of a living freshwater mussel**, where the embryos develop protected — and the mussel's own larvae hitch a ride back on the fish. Losing the host mussels is how satoyama drainage kills the fish. |
| **koi** | *Cyprinus rubrofuscus* | 5 | hatchling → **chigyo → tosai → nisai → sansai** | Real nishikigoi age classes, not the generic ladder — see *Departure 1* below. Note the scientific name: modern taxonomy puts nishikigoi on the Amur carp, **not** the European *C. carpio*. |
| **genji firefly** | *Luciola cruciata* | 5 | egg → larva → **late instar** → pupa → adult | Complete metamorphosis, and every stage is visually distinct. The larva is **aquatic** — it lives in clean flowing water eating *Semisulcospira* snails, then crawls out onto the bank to pupate — so the species needs clean water *and* a managed bank, which is satoyama in one animal. Splitting the ~9-month larval phase at the final instar is a real entomological distinction and gives the ladder its fifth drawable stage. Both the eggs and the pupa glow, not just the adult. |
| **Japanese giant salamander** | *Andrias japonicus* | **7** | hatchling → gilled larva → late larva → metamorph → juvenile → sub-adult → adult | Ties the snowflake moray for the longest ladder in the app, and earns it: it hatches with a yolk sac, spends about three years as a larva with iconic **external gills**, then genuinely metamorphoses (losing them) before a decades-long adulthood. *Andrias* is **not** neotenic — that's the axolotl — but it does stay fully aquatic for life, so unlike the firefly it never leaves the tank. |

**Departure 1 — koi uses hobby vocabulary, and that IS the educational hook.** *Chigyo* (稚魚, fry), *tosai* (当歳, in its first year), *nisai* (two-year-old) and *sansai* (three-year-old) are the actual age classes nishikigoi breeders and shows use, worldwide and untranslated. Swapping them for the generic *fry → juvenile → sub-adult → mature* would delete the only thing that makes a koi tank different from a goldfish tank. *Sansai* is the terminal stage because that's the age a koi's pattern is considered set and it is judged as a serious show fish — not because the animal stops (koi live for decades). **Localization follows the `leptocephalus` precedent already in the catalog**: a technical term is adapted to each locale's orthography rather than translated away or left raw. The Latin-script locales keep the romanization the international hobby already uses (*Tosai*, *Nisai*, *Sansai*), `ja` gets the kanji (当歳 / 二歳 / 三歳), and the Chinese catalogs get the transparent local form (当岁 / 二岁 / 三岁 · 當歲 / 二歲 / 三歲) exactly as *Leptocephalus* became 柳叶鳗.

**Departure 2 — the genji firefly's adult leaves the water, and it is carried by sprites and the journey, not by new animation code.** This is the one roster entry that bends "the creature swims in the tank," deliberately: a glowing creature lifting off dark water is the best completion moment available. Resolving what that means concretely:

- **The gallery portrait needs nothing new.** A cell renders the terminal-stage sprite at a constant ~80×80 against the theme tint (§3.9). For the firefly that sprite is the winged, glowing adult. It is a sprite swap, which is all the gallery ever does.
- **The completion bloom needs nothing new either, and must not get a bespoke path.** The §3.7.2 vocabulary is a theme-tinted glow ring plus a rising cascade, at a constant creature size. The glow half is *more* apt for a firefly than for any fish — the animal literally is a glow. The rising half is carried by the journey rather than by bubbles: `firefly-dusk` paints `.fireflies`, the only new particle kind with a **positive** `yAcceleration`, so at the moment of completion the scene is already full of rising lights and the creature has become one of them.
- **So the lift-off lives in the stage-5 sprite** (the adult in the air above the water line) **and in the journey around it.** Do not special-case the firefly in `TankScene` — a bespoke branch buys a few frames of polish and permanently forks the one animation path every species shares.

**Amazon roster — per-species biology.** Eight species, four animal classes, and the app's only mammal. The theme is deliberately the *basin* rather than the main channel — flooded forest, blackwater tributary, floodplain lake — which is what lets a bromeliad frog and a river dolphin share a roster.

| Species | Scientific name | Stages | Ladder | Why this shape |
|---|---|---|---|---|
| **angelfish** | *Pterophyllum scalare* | 5 | hatchling → fry → juvenile → sub-adult → mature | **Unchanged — only its theme moved.** A South American cichlid that shares nothing but a name with the saltwater angelfishes. Its id, ladder and every shipped asset are untouched, which is exactly why the correction was safe to make after ship. |
| **river stingray** | *Potamotrygon motoro* | 3 | pup → juvenile → adult | A live-bearer, so no egg and no larva: a pup arrives as a finished miniature. The short ladder also buys the roster its "two big punches" rhythm (~7.5 logs per advance on a first tank) against the arapaima's and the frog's five. The deeper hook is what these rays *lost* — the urea retention every marine ray uses to balance seawater — so they cannot go back to the sea. |
| **Amazon river dolphin** | *Inia geoffrensis* | 4 | calf → juvenile → sub-adult → adult | The standard cetacean ladder, and the app's only mammal. Unusually, the visible payoff is colour rather than shape: the boto is born grey and pinkens with age, much of it scar tissue on the males that fight. Its neck vertebrae are unfused — it can turn its head, which no marine dolphin can — because it swims between drowned trunks. |
| **red-bellied piranha** | *Pygocentrus nattereri* | 5 | hatchling → fry → juvenile → sub-adult → mature | The generic ladder, and the roster's one household name. The encyclopedia entry exists to take the reputation apart: it is mostly a scavenger, and shoaling is a defence against caimans and river dolphins rather than a hunting pack. |
| **electric eel** | *Electrophorus voltai* | 5 | hatchling → **larva** → juvenile → sub-adult → **adult** | Not an eel at all but a knifefish. `adult` rather than `mature` because the last transition finishes the weapon: *E. voltai*, split out of the genus only in 2019, discharges at up to 860 volts, the strongest bioelectric output measured in any animal. |
| **silver arowana** | *Osteoglossum bicirrhosum* | 5 | **yolk-sac fry** → fry → juvenile → sub-adult → adult | Stage 1 is the rosy-bitterling move — the species' most remarkable fact used as a drawable stage. The father mouthbroods for about two months and the fry he finally releases still carry **a yolk sac larger than their own heads**. Deliberately *not* the brooded egg: that cannot be drawn without putting the father in frame, and the tank stars one creature. |
| **arapaima** | *Arapaima gigas* | **6** | hatchling → **head-gland larva** → **fingerling** → juvenile → sub-adult → adult | Stage 2 is real and is not padding: the young shoal in a cloud directly above the father's head, feeding on a pheromone-bearing secretion from glands in his skull. It is the arapaima's answer to the arowana's mouthbrooding — two giant osteoglossids solving one problem in opposite directions, which is why they sit in one roster. `fingerling` is the aquaculture term, and the right one for a fish farmed across Amazonia. |
| **mimic poison frog** | *Ranitomeya imitator* | **6** | egg → tadpole → **hind-limb tadpole** → **four-limb tadpole** → froglet → adult | The catalog's second complete metamorphosis after the firefly, and the densest ladder Amazon ships. Splitting the tadpole three ways is the honest encoding of an anuran — hind limbs emerge well before forelimbs, and the froglet still carries a tail stub. Also the textbook case of Müllerian mimicry in a vertebrate and one of the very few **monogamous** amphibians. |

**The adult frog leaves the water, exactly as the firefly's does — and it is handled the same way.** The lift-off lives in the stage-6 sprite (the frog on a bromeliad leaf above the surface) and in nothing else. **Do not branch `TankScene` for it.** The firefly's note above spells out why: a bespoke path buys a few frames of polish and permanently forks the one animation path every species shares.

The code stores a per-species `growthStages: [GrowthStage]` array (stage ids are biological terms); the UI looks up the localized display name per stage when rendering the species detail screen (§3.14) and the tank-cumulative caption.

| **Companions per tank** | **1 aquatic creature** *(locked in)* | Direct transposition of the steps-garden precedent's "one plant per pot" mechanic - the central creature (fish OR non-fish; marine in the three ocean themes, freshwater in Satoyama and Amazon, per the species roster above) is the tank's star. Large enough to read as a recognizable 2D cartoon character (~64-80px rendered on iPhone), nameable, distinct, becomes a pet-like character over the tank's lifecycle (about 4 days for tank #1, 5 for #2 and 6 for #3+ at 10k steps a day, per the ramp). Each completed tank archives to the gallery as a named, recognizable creature - the gallery becomes a roster of characters across tanks (vs. an anonymous "Tank #4" list). |
| **Steps → creature-stage progression** | **N steps = 1 stage transition** *(N = stepsBudget ÷ (stageCount − 1) - varies by ordinal AND species)* | For a **5-stage species** (4 segments): Tank #1 = **10,000 steps/stage** (40,000 / 4). Tank #2 = **12,500**. Tank #3+ = **15,000**. A 6-stage jellyfish or 3-stage gulper eel spreads the same per-ordinal budget across more / fewer transitions. At each segment milestone the creature visibly advances a stage: **coloration deepens, biological detail develops** (fin/tentacle/limb development depending on species) - rendered as a per-stage **sprite swap at a constant on-screen size; the creature never changes size**. One delivery that crosses several lines (a long walk synced at once, or a history import) emits one advance per stage it passed, so analytics counts every stage the creature reached. |
| **Per-step feedback (steady drift)** | **Creature motion + environment shift** | The tank's central creature is steps-driven for *position and surroundings*: as the steps bar fills, the creature visibly moves across the tank (e.g., from one side to the opposite by 5/5) and the surrounding environment (backdrop tone, depth, subtle scenery accents) shifts to suggest the fish has "swum to a new place." Walking is the metric users do passively in the background, so the visual reward also surfaces passively - open the app after a long walk and the creature is somewhere new, maybe a stage older, with the scene visibly transformed, no explicit "tap to apply" moment. |
| **Companion species selection** | **Theme-driven, user-picks-from-list** *(locked in)* | Each tank theme has a multi-species roster: 3 for Freshwater (free), 7 for Tropical Reef (paid), 7 for Deep Sea (paid), 7 for Satoyama (paid), 8 for Amazon (paid). The user **explicitly picks one species** at tank creation (not RNG) per the next-tank flow above. Locked into `Tank.companionSpecies` on tank creation; cannot change mid-tank. Free repetition is allowed — picking the same species twice in a row is fine. |
| **Steps bar role** | Drives the creature's stages, its motion + the environment shift, AND tank completion | The steps bar is the whole tank: (1) each growth segment walked advances the **creature one stage**; (2) as it fills, the creature visibly swims across the tank and the backdrop / scenery transitions toward a new state, conveying "the fish is on a journey to a new place"; (3) the full bar completes and archives the tank. The tank visual at any point = theme backdrop (variant tied to steps progress) + the creature at its current stage, positioned by the steps progress. |
| **Per-segment thresholds** | Linear (growth segment `k` = `k / (stageCount − 1)` of the step budget; the journey's scenery at `k / 5`) | Could shift to ease-in or ease-out if early TestFlight users report a "stuck plateau" feeling around the mid-bar transition. |
| **Sleep & mindful budgets (v1.1 / v1.2)** | TBD | Defer until those features are spec-frozen. |

`ProgressionBudgets` exposes the budget as an ordinal-aware function:

```swift
enum ProgressionBudgets {
    // Fallback only. Production tanks snapshot per-tank segment counts at
    // creation (immutable for the tank's life):
    //   growthSegmentsPerBar = max(1, species.stageCount - 1)  // 1 per stage transition
    //   stepsSegmentsPerBar  = journey.segmentsPerBar          // 5 for every v1 journey
    static let defaultSegmentsPerBar = 5

    static func stepsBudget(forTankOrdinal n: Int) -> Int {
        switch n {
        case 1:  return 40_000
        case 2:  return 50_000
        default: return 60_000
        }
    }
}
```

The "tank ordinal" is the user's lifetime tank number (their 1st-ever / 2nd-ever / 3rd-ever-and-onward tank), persisted in `@Shared(.appStorage("lifetimeTanksStarted"))` and incremented at tank-creation time - not at tank-completion, so abandoning the app mid-tank-1 doesn't reset the ramp. Once incremented past 2, every future tank uses the steady-state 60k budget.

**Edge cases:**

- **Steps bar never fills during the tank's lifecycle** - the tank does not complete, and the creature stays at the stage its steps reached. Pixfin targets walkers as a baseline assumption (Features §1) - steps are the whole loop, so opting out of walking opts out of growing a creature. If reviews surface a meaningful low-mobility user cohort post-launch, the answer is a different input, not a toggle that completes tanks without one.
- **User imports historical HealthKit data** that exceeds the steps budget on Day 1 - the bar instantly fills: the creature advances straight to its terminal stage and the tank completes. The *printed* delta is bounded to the budget by `ProgressionBudgets.creditedStepDelta`, so it reads "40,000 / 40,000" rather than the raw import. **Analytics carries no step count at all** - `progression_steps_bar_filled` used to send the raw delta, which is exactly this user's imported lifetime total, and a HealthKit-derived measurement must not reach a third party; that event is gone (a full bar is completion now), and steps reach analytics only as `tank_viewed`'s bucketed `steps_segment`. A near-instant first tank is fine - it is a nicer onboarding for an active user, and the next tank starts from zero.
- **Bar already full when the app opens** - e.g. steps crossed the budget in the background (or while the app was closed), so the completion was never detected live. On the next open the tank is **reconciled**: `ProgressionFeature.start` emits a launch-completion (`tankCompletedOnLaunch`), the tank archives, and the completed-scene screen shows with the bloom - **no push** (the user is opening the app to it). This is the recovery path for any tank that reaches a full bar without the live completion check having run; guarded so an already-archived tank never re-fires. (Completion is not purely edge-triggered: the live `stepsChanged` check AND this launch reconcile both lead to archival.)
- **User changes theme mid-tank** — not allowed in v1.0; theme is locked at tank start. Reconsider in v1.1+ if reviews ask for it.
- **Mid-tank abandonment** — **not allowed.** Once a tank is started, the user must run it to completion. There is no "delete this tank and start over" option in v1.0 — that path would invite users to gaming the species-picker (reroll until they get the species they want) and would conflict with §5 principle 1 (*never punish the user* — abandonment is a self-inflicted progress wipe). If a user genuinely picked a fish they regret, they can rename it any time per §3.12 to reframe the relationship. Reconsider in v1.1+ only if review evidence demands it.
- **User uninstalls + reinstalls** — `currentTank` lives in `@Shared(.fileStorage)` inside the App Group container per Stack §2.3. Reinstall on the same Apple ID + iCloud restores it via CloudKit sync (§3.5). Reinstall on a fresh device with no iCloud restore = a new tank.

### 3.7.2 — Stage-transition animation

The visible per-stage transition event from §3.7 - fired when the steps bar reaches a growth-segment boundary a step delivery crossed, advancing the drawn `Tank.companion` to the next stage while the bar waits at the line. ~1.2s in-place transformation moment, designed to satisfy §5's TikTok-shareability constraint at every stage advance (`stageCount − 1` events per tank - 2 for a 3-stage species up to 6 for the 7-stage moray, per §3.8.1's per-species growth tables), not only at tank completion. It is a sprite change, **not** a size change - the creature renders at a constant size throughout.

**Animation sequence:**

1. **Soft glow ring + bubble burst** around the creature. Theme-tinted glow (Freshwater = soft cyan; Tropical Reef = warm gold; Deep Sea = cool indigo). Bubbles drift upward and fade as they reach the surface.
2. **Old sprite fades behind the glow**, holding for ~0.3s while the burst peaks. (A brief ~110% scale-pop is a pure animation flourish, not a stage size change — both stages share the same resting size.)
3. **The next stage's sprite cross-fades in at the same on-screen size** (more saturated, more biologically-detailed - never larger) as the glow contracts and dissipates. The home-screen day-counter line (§3.7) has named the new stage since the flourish started (step 1): it follows the drawn stage, which changes as the transformation begins, so it never names a stage the bar has not reached.

The "coloration deepens, biological detail develops" framing from §3.7.1 is satisfied by the per-stage sprite differences themselves (sprite-per-stage rather than runtime morphing), rendered at a constant on-screen size — the creature never changes size. The animation just sequences the swap.

**Tank-completion bloom (§3.7.1 trigger sequence step 1) reuses this vocabulary at higher intensity** — longer bubble cascade (~3s), larger glow ring, broader theme-tint sweep across the full tank (not just around the creature), stronger haptic. One visual language, two intensities: the user learns "bubble + glow = something grew" and reads tank completion as the climactic version of the same event.

**Onboarding's meet page plays it too, and that is the first time anybody sees it** (§3.10): on the reader's own companion as they drag the bar under it, one stage-up per line crossed, each waiting for the last, and a drag back below a line swaps the earlier stage in at once, with no flourish. The flourish lives in `CreatureStageTransitionAnimation`, lifted out of `TankScene` so the tank and onboarding's `CreatureShowcaseView` run one definition, the way `CreatureReactionAnimation` already was; the page plays it at the tank's own pace and blooms the ring as far as its smaller scene allows. That is the point of showing it there: the reader recognises their own creature's first stage-up days later. Page one played it first, on a betta growing up by itself, until its drawn iPhone replaced the growth.

**The haptic follows the same one-language-two-intensities rule.** A stage advance is a single `.heavy` hit; completion is the same `.heavy` with the `.success` notification *pattern* on top - literally the milestone plus a payoff, which is the haptic form of the bloom reusing the stage flourish at higher intensity. The step that completes a tank also crosses its last stage line, so on the phone the two land one transformation apart and read as one escalating event: the milestone as the creature matures on the full bar, the payoff as the celebration takes the screen. On the **wrist** the two can never stack: the milestone is derived from a single snapshot diff, and completion supersedes an advance in that switch.

**A stage-up plays when the bar reaches its line, and the bar waits for it.** The advance is true the moment the delivery lands, but the bar is still short of the line that makes it true (§3.7), so the advance is owed until the travel carries the bar there. Then the bar stops, the transformation plays, and the bar sets off again on the transformation's own `stageTransitionFinished` - so the stop is `StageTransition.duration` by construction, and lengthening a beat lengthens the stop with it. The creature is drawn at its new stage from the moment the transformation starts, in the same reducer turn, so the scene never meets the new sprite without the flourish that reveals it. The milestone haptic rides the same moment: a buzz is a claim that something just happened on screen, and it is only true at the line. Nothing about the *authoritative* advance moves - progression still reports it at the instant the steps land.

**A stage crossed off screen is owed, not parked.** The steps bar is held back while nobody is watching (§3.7), and the creature is held with it, so the stage-up plays on the return exactly as it would have on screen: when the catch-up reaches the line that stage was bought at, with the bar stopped there. It used to be parked instead - raised on the scene with its countdown withheld, and replayed on the return - which needed a wait of its own for the bar and still drew the creature at its new stage before the flourish arrived. What is still parked is the **completion bloom**, and what follows is that holding.

 A HealthKit step delivery can land the final segment with the app backgrounded, and the tank archives on the spot. The bloom's window exists to be watched, so running it against a screen nobody is looking at would throw the celebration away: the user would next open the app to a finished tank with no glow, no bubbles and no cross-fade. Instead the bloom is parked - the state is set, its countdown withheld - and the countdown starts when the tank is visible again. Visibility is both halves and neither implies the other: backgrounding the app does not fire the view's disappear callback, so the tank still counts as "the visible tab" with the phone in a pocket, while switching tabs leaves the app foregrounded. (A background relaunch of a *terminated* app usually builds the tank view anyway, and that view delivers its visibility and its not-active phase like any other, so a bloom raised then is parked too. The one path this does not cover is a relaunch that connects no scene, where no view lifecycle runs at all: a bloom raised there runs out unseen. That is accepted rather than fixed, since a background relaunch almost always builds the view, and the completed screen replays its bloom when the user opens the tank anyway.)

**Open polish items (defer to implementation):**
- ~~Haptic intensity per stage event (likely a single soft tap, calibrated against the bloom haptic in-device).~~ **Resolved: a `.heavy` impact at full intensity, on both devices** (`.directionUp` on the wrist, the Taptic engine's nearest equivalent - it has no weight axis to follow the iOS change along). Not a soft tap - a growth stage is the thing the whole walking loop is for, and it lands two to six times across a tank, so it can afford to be the biggest single hit in the app. The bloom's own haptic stays above it by carrying this same `.heavy` *and* a `.success` pattern on top, so completion out-does a stage advance by ceremony rather than by out-weighing it.
- ~~Whether the creature's `steps`-driven swim motion (§3.7.1) freezes for the transformation or continues through it.~~ **Resolved: it freezes** — clearer share-clip framing. The window is **derived from the animation** (`StageTransition.Beat.total` + a 0.20s settle margin ≈ 1.16s), not picked: it was originally a flat 1.5s against a 0.96s flourish, which left every morph ending on **0.54s of a pixel-identical creature** — no action still running, and the swim still suppressed. A creature held perfectly still is what makes the resumption read as a glitch rather than as motion, so the window must track the flourish rather than outlive it.
  - **What freezes is the swim, not the creature's place.** The flourish animates only alpha and scale, so the creature keeps following its rest point while it plays, on a critically damped spring with a 0.9s response (`TankScene.restPointResponse`). It matters most at completion: the completed screen centres the creature on the scene rather than in the active screen's water band, about 80pt lower on a phone, and `TankAuraView` draws its arrival burst, halo and vignette around that centre from the first frame. Freezing position as well held the fish at the old height, off-centre in its own aura, for the whole 1.16s window, then dropped it into place 1.3s into the celebration. The glow ring and bubble burst are re-pinned to the creature every tick so they stay centred on it. A tap reaction still freezes everything, because its action moves the creature itself.

### 3.7.3 - Today's walk

The one thing on the tank that asks for **more** steps. A line under the steps bar, inside the same glass panel:

```
(ring) Today 2,900 / 4,800                about 20 min left
       Keep it up and Sunny reaches the next stage by Thursday.
```

Once the goal is met the ring becomes a check and the status reads *"Goal met"*.

- **Why it exists: the bar is a goal too far away to act on.** A stage is 10,000 to 20,000 steps and a tank 40,000 to 60,000 - several days at the pace real users walk. The bar answers "how is my tank doing" and nothing on the tank answered "what should I do today", which is the only question that changes anyone's afternoon. So this is a goal sized to the person, for today, and tied to the creature.
- **The goal is personal, never a fixed 10,000.** `DailyWalkGoal`: the reader's average over the seven whole days before today - recorded days only, rounded to the nearest hundred, `StepPace`'s own reading - plus 500 steps, about five minutes of walking, with a floor of 1,000. Ten thousand is out of reach for someone who walks three thousand and means nothing to someone who walks twelve. A week with fewer than three recorded days gets a starter goal until there is a week to set one from: 3,500 to 10,000 steps, from how active the reader said their days are on the onboarding tour's activity page, or 5,000 for a reader who was never asked. **It moves with the reader**: the week slides a day at a time, so days that meet the goal lift the next one a little and days that miss it lower it, and nobody is told which.
- **It is the plan onboarding and the paywall already showed.** Onboarding's first page promises it (*"A plan made for you"*, its second slide), and the plan page (§3.10) leads with *"Your plan: 4,800 steps a day"*, which the paywall's walk page draws beside the week it came from (§3.16), set by the same rule from the same week - the plan page, without one, from the same starting goal - so what the reader was promised before the price is the line they meet under the bar. The Progress tab's Your plan card (§3.19) keeps it every day after: the same goal, with the time left beside it.
- **Time, not steps, for what is left.** People plan a walk in minutes, so the remainder is shown at about 100 steps a minute, rounded up (a few steps short is never "0 min") and past ten minutes to a multiple of five, since the line says "about". The system formats the unit, so it is localized and pluralized in every language; VoiceOver gets the whole word ("about 20 minutes left") where the eye gets the abbreviation. The count and the time left share a line where they fit and stack where they do not, which is what a German unit beside a five-digit count needs on the narrowest phone.
- **The projection is honest arithmetic, and only ever the next stage.** It counts from the tank's live step count (the statement is about the tank, not the frame the bar is drawing), assumes the goal is walked every day from here with today's remainder first, and names the day the next growth line is crossed: *"today"*, *"tomorrow"* or *"by Thursday"*, and *"finishes growing"* for the last line. Each is a whole phrase in the catalog, preposition included, because languages disagree about which of the three takes one. **A stage more than six days out gets no line at all** rather than a discouraging one, and a full bar gets none. Projecting further than the next stage would be promising a week nobody has planned.
- **It shows wherever the tank does**: here and on the Progress tab's Your plan card (§3.19), and from the snapshot the phone writes on the home-screen widget, the Lock Screen (§3.1), the watch face and the watch app (§3.4), where a ring is today's walk and a bar the tank. Those cannot read Health, so they are only as fresh as the phone's last step delivery and start each new day from no steps against the last goal read; the watch app buzzes as a delivery closes the ring while it is open, and nothing is pushed (§3.6).
- **Nothing happens when a day falls short.** No streak, no count of missed days, no message, no failed state: at midnight the line simply starts again from nothing (§5 principle 1). The Progress tab keeps no streak either (§3.19).
- **Met, on screen: a cheer, once a day.** The first time the goal is seen met that day, the creature does its loop-the-loop (the `.loop` tap reaction) and the phone plays a `.success` notification - the payoff half of completion's haptic pair, without the `.heavy` hit that belongs to growth (§3.7.1's rule that every cue derives from that pair). It waits for everything that would hide it: the tank on screen and in the foreground, nothing presented over it (the reminders, the paywall, the morph offer, the widget how-to, the creature's detail sheet), the bar at rest and no reaction or stage-up playing. So a walk read on a return is cheered after the bar's catch-up and its stage-ups rather than over them, and a goal met while the app was away is cheered on the first look that day rather than never. **It is asked after every action**, which is what makes "when somebody can see it" cheap to get right: everything it needs is state, so it simply goes on the first action after which all of it holds. The day it was cheered is persisted (`dailyWalkCheeredDay`), so a relaunch never cheers the same walk twice. Reduce Motion skips the loop and keeps the haptic. **Screenshot capture and the video takes suppress it** - all but one: they read the curated week, whose today is over its goal, and a loop would land in a screenshot or at the top of a take. The exception is the App Preview's `bubbles-day3` take (`VideoShot.stepsGoal`), which walks its own dated week and climbs across today's goal on camera to film the cheer (Part IV §2).
- **When it reads.** One HealthKit query - `dailySteps` over the week before today plus today, so the two numbers side by side always come from the same read - on the first readable access answer, every step delivery, every return to the foreground, every switch back to the tab, at midnight, and when a tank starts. Only for a running tank, and **never on the optimistic default**: `canReadSteps` starts true so the connect prompt cannot flash at launch, and reading on that default would put *"Today 0 / 5,000"* in front of somebody with no access at all. The read waits for HealthSync's answer (`hasStepsAccessAnswer`), and without access the connect prompt takes the line's place, since a goal nobody can walk toward is not a goal. A failed read - a locked store, a permission since revoked - leaves the line as it was. A relaunch draws the walk last read that day at once, from the persisted slice below, before any of these.
- **The walk and its goal are persisted, and the reminders state the goal.** `@Shared(.dailyWalk)` holds the last walk read, device-local and never mirrored, written only when a read moves it and cleared by a denial; `WatchSyncFeature` carries it to the widget and the watch in the snapshot. `@Shared(.appStorage("dailyWalkGoal"))` holds the last goal read; a change re-queues the walk reminders with the new number in their text (§3.15), and launch re-queues them with the stored one.
- **Never reported as a number.** Today's steps and the goal are both HealthKit-derived measurements of the user, so neither rides an analytics event, not even bucketed. What is counted is the cheer: **`tank_daily_walk_met`**, at most once a day, carrying the connect prompt's shape (`tank_id`, `tank_ordinal`, `day_number`) - never from a background delivery, because it is only emitted when the loop plays in front of somebody.
- **How to read the result.** The feature exists to raise steps, and steps per active day is exactly what analytics may not carry, so it has to be read through what steps move. Two numbers: `tank_daily_walk_met` over the active days that had a `tank_viewed`, which is the share of days somebody met their goal while looking; and the downstream pace of the tank itself - `tank_archived_to_gallery`'s `days_to_complete` and stage advances per week - before and after 3.0.0. More walking finishes tanks sooner, and that shows up in both without a single step count leaving the device. Whether the ring on the widget and the watch adds anything reads the first number again, on devices whose `widget_active` lists a family against devices that never report one; whoever places a widget may walk more anyway, so read it for direction, not effect.
- **Dev builds show the whole mock count as today.** The DEBUG HealthKit mock puts every step it is given on the day it was given them, and a seed gives them at launch, so a seeded tank reads *"Today 48,000 / 5,000"*. `-uitest-screenshot-progress YES` gives the mock a plausible history; the captures that draw a running tank read that history or walking seeded day by day (`MockHealthKitService.setWalks`), so today's walk reads as a real day (Part IV §1).

### 3.8 — Tank themes
- **Source:** SG "Premium Gold seeds = different designs each time" (proven monetization mechanic)
- Five themes, in display order: Freshwater (free), Amazon River (subscription), Tropical Reef (subscription), Satoyama 里山 (subscription), Deep Sea (subscription)
- Each theme has unique species, a lighting palette, and journeys (per §3.8.1).
- Theme is picked at the start of each tank via `ThemePickerFeature` per §3.7.1's next-tank flow.
- **Same-theme repetition is allowed** — paid users can pick Tropical Reef twice in a row, no enforced rotation. The species-picker reroll is the within-theme variety mechanism (paid user can also pick the same species twice in a row if they want).
- More themes added post-launch as a subscriber benefit.
- **The order they appear in is a merchandising decision, not the order they shipped** - see the paragraph below.

**Theme order: Freshwater · Amazon River · Tropical Reef · Satoyama 里山 · Deep Sea.** One order serves four surfaces - `SpeciesTheme.allCases` drives the theme picker, the Encyclopedia's sections, the Gallery's collection sections (§3.9) and the paywall's gradient strip (§3.16) - so reordering moves all four together, which is the point rather than a side effect: a user who scrolls the Gallery and then opens the picker meets the same sequence twice. **The paywall's biomes sentence beside that strip is the one exception** (`Paywall.Benefit.Themes.Body`): it names the same order as hand-written copy in all nine catalogs, so a reorder has to rewrite it by hand. It has drifted once already, listing the biomes in release order next to bands in this one.

**It used to be the order the themes shipped, which left Amazon in the slot nobody taps.** Over the first eleven days live - 26 users reached the picker, 9 of them tapped a locked theme - taps down positions 2 to 5 ran **10 / 5 / 0 / 0**, an exact copy of the list order. At that sample size position and preference are fully confounded, and positions 4 and 5 sit below the fold on the smaller phones in the sample (an 812pt iPhone among them), so a zero there is not a preference signal. **Sorting by those numbers would only have re-confirmed the order that produced them**, which is why this is a deliberate tie-break rather than a sort.

**Amazon leads the paid biomes to break that tie, and it earns the slot on its own merits**: the largest roster in the app at eight species, and the one carrying animals a user already has an opinion about before opening the picker (§3.8.1). The evidence that made it the pick rather than a coin flip is the Gallery, where Amazon sits *even deeper* and still out-tapped Deep Sea 3 taps / 2 users to zero. Deep Sea takes the last slot in exchange - it is the roster whose lead pitch needed the most repair (§3.8.1's *Deep Sea additions*: it shipped as three toothy predators and needed the opposite), so it is the paid theme least costly to demote. The relative placing of Tropical Reef, Satoyama and Deep Sea is a much weaker call than Amazon's promotion, and should not be defended as if it were data.

**How to read the next result, which is the whole reason the change is worth making.** The useful comparison is **Amazon's share now against Amazon's share before**, never Amazon against Tropical Reef inside one build - the new ranking will be partly positional too, so a within-build ranking answers nothing it did not answer last time. If Amazon takes the top share from position 2, position was driving the whole thing and the picker needs a real fix (fewer cards above the fold, or a rotation) rather than another reorder. If Tropical Reef holds from position 3, the interest in it is real. **Read it against `paywall_viewed`'s `theme`** (§3.16), which lands with the same release and is the first build to record which biome actually gated the user - a sharper question than which card got tapped, because it is answered by people who wanted the thing enough to hit the gate.

**Every row in the new-tank flow previews the water that picking it produces** - the theme step and the "Pick a scene" step (§3.8.1) both. Rows in identical glass read as one product with a brightness slider, the failure §3.16's theme-band tile already exists to avoid, so each row's 56pt tile draws that scene's **real water at full strength** and the card behind it takes a **0.35 wash** of the same water.

**On the theme step that means the journey palette, not the `Theme.<Biome>.Stop*` gallery identity, and on three of the five themes those are different colours.** Tropical Reef, Deep Sea and Satoyama each render a *dedicated* journey palette, so the identity colour and the colour tapping the row produces do not match. The reef is the clearest case: its gallery palette opens on coral while `tropical-reef-swim` is a vivid turquoise. A tile drawn from the identity palette is showing a colour the row does not produce, which is the one thing a picker tile must not do. `NewTankFlowSwatchTests` pins it, because repointing the tile at `galleryGradientColorIDs` would compile, look plausible, and quietly put the coral back.

**On the scene step the keyframe's hue shift is load-bearing rather than decorative.** Within one theme the rows differ *only* by scene, and two of them can share a palette outright: Freshwater's `freshwater-drift` and `quiet-pond` both draw the theme gradient and are told apart by their hue ramp alone (+24° against 0° at the flow's fixed progress). Drop the shift and those two tiles are identical.

**The tile shows the middle two stops, and both dropped ends are load-bearing.** Stop1 is the pale surface of the water column and Stop4 its dark floor, so each is where a palette has least chroma - but the deciding reason is that each breaks the glyph on some scene, and neither failure is visible from any one theme's rows. Measured across all seventeen journeys in both appearances, against the best achromatic glyph available: **keeping Stop1 fails `moonlit-reef` (2.70:1) and `firefly-dusk` (2.84:1)** - night scenes whose Light palette opens bright, so a tile of the top of the column is mid-tone and takes neither a white glyph nor a dark one - while **keeping Stop4 fails `maple-fall` (2.39:1), `flooded-forest` and `river-storm` (2.99:1) and `tropical-reef-swim` (3.00:1)**. The middle two clear it everywhere with **4.02:1** at worst against the 3:1 non-text floor.

**The glyph's colour is decided per row, from that row's own water**, via `SceneOverlay.isBrightInLightMode` - the flag the header text already reads over the same water rendered full-screen. It has to be per-row on both steps: four of the five theme tiles are bright in Light mode and Deep Sea's is not, and a single theme's scene list mixes a bright daytime swim with a moonlit night. It is deliberately **not** `sceneOverlayForegroundStyle()`, which is the right tool for chrome sitting on *glass* and forces the dark treatment whenever the glass fallback is showing - the tile is a gradient and renders identically either way, so borrowing that rule would put a dark glyph on the night scenes for every Reduce Transparency user in Light mode.

**The card's wash stays a wash, and that asymmetry with the tile is the design.** A card carries its label on the tint while a tile does not, and on the theme step the label is scene-adaptive - it reads the *selected* theme's journey, or Still Water before one is picked, so the first tap re-colours the text on every card at once while each card keeps its own tint. At full strength that breaks in both directions: white text on Dragon Gate's near-white Stop1 at **1.16:1**, dark text on Deep Sea Descent's Stop3 at **1.79:1**. At 0.35 the worst case over the extreme bases is **5.50:1**, and the wash only reaches the 4.5:1 floor at 0.50. **0.40 is the ceiling**: past it the tint rather than the scene decides the card's brightness, so the label has to stop being scene-adaptive to follow - a different change from turning the number up.

**The theme step's own backdrop is Still Water until a theme is picked** - the app's "nothing chosen yet" water (Stack §3.1.1), and the same scene the first onboarding page opens on. It used to fall back to Freshwater's, which is the backdrop version of the preselection this section already argues against: a screen selling four paid biomes arrived painted in the free one's water. `NewTankFlowBackground.journey` is optional for this, and `NewTankFlowScene.isBrightInLightMode(journey:)` is what lets the chrome flip with it, since Still Water has no journey id to look up. Tapping a theme swaps the water and re-tints the chrome live, exactly as swapping between two themes already did.

**Nothing is locked on either step.** Four of the five themes and their scenes used to carry a lock and a "Premium" line; the hard paywall is the only paywall now (§3.16), so every row selects.

**Two dead ends, recorded so they are not re-tried.** Drawing a tile from the theme's **dark** stops (i.e. `ThemeBackdrop`) is the obvious way to guarantee a white glyph and it produces near-black squares: those stops are authored as night water, so they are desaturated *as well as* dark - value 0.03-0.56, with three of the five themes topping out at or under 0.27. And a floor on the wash is deliberately not asserted in place of the ceiling: it sits under clear Liquid Glass over moving water, whose blur and lightening is not a documented formula, so unlike the tile's the composited card colour cannot be computed - only the perturbation the wash adds to it.
**Every step's primary CTA is pinned below the scroll view, not parked at the end of it.** It used to be the last thing in the scrolling content, which put it below the fold on every phone - the theme step runs ~877pt of content against ~670pt of visible height on a 6.1" - so advancing meant scrolling past every card first, every time. Pinned, it is always on screen and always in the thumb zone, and the partially-clipped last row becomes the scroll cue the button used to be the only signal of. The naming step gains most: its name field auto-focuses, so the keyboard is up on arrival and the confirm CTA used to sit behind it. A bar below the scroll view rides above the keyboard, which is the one place that button has always needed to be.

**A navigation-bar item was the other candidate and lost on three counts.** It keeps the CTA visible for free and costs no vertical space, which is why the Encyclopedia's "Raise this one" CTA *is* a bar item (§3.14) - but that one is secondary to reading the entry, where quiet is correct. Here: top-right on a 6.9" phone is the least reachable point on the screen, so it trades "scroll down" for "stretch up" rather than removing the effort; back-left plus confirm-right is Cancel/Done grammar, right for a modal edit and wrong for a linear four-step flow where forward motion is conventionally bottom-anchored; and a bar item cannot carry `glassButtonStyle()` (Stack §3.0 - bar items take system glass and a style helper makes them match the bar *worse*), so the flow's primary action would stop looking like every other primary action in the app.

**The scroll view ends at the bar's top edge rather than running under it**, which is why the flow composes a `VStack` rather than using `.safeAreaInset(edge: .bottom)`. The inset is the more idiomatic modifier and was the first cut, but its whole purpose is to let content scroll *behind* the pinned control - and this CTA is clear glass over live water, so a card sliding under it showed through the button as doubled, mirrored text. The two ways out are an opaque scrim behind the bar, which puts a hard band across the water the entire flow is built on, or ending the scroll view where the bar begins. The second keeps the water unbroken, and costs only that the last row can no longer peek under the button.

**Each step's CTA takes the accent-tinted glass capsule** (Stack §3.0) - the same one the completed tank's "Start a new tank" and the paywall's purchase button wear, so every control that moves the user forward reads as one control. A clear capsule takes its colour from what is behind it, and behind these four steps is the water.

**Nothing is preselected on any of the three picker steps, and Continue tells you so rather than sitting dead.** All three used to arrive with an answer already filled in - the theme step on `allCases.first { !$0.isPremium }`, the scene step on that theme's canonical default, the creature step on `?? species.first` once its roster resolved - so Continue was reachable in one tap. That is a real thing to give up, and it was given up because **a seed is an answer the app supplies on the user's behalf**. On the theme step the answer it supplied was Freshwater: the free biome, pre-picked on the screen selling four paid ones, with its water already painted behind the cards. A tap through without reading chose it. The scene step's seed was the same trade one level down - a scene the app picked, rendered as that step's own backdrop, indistinguishable at a glance from one the reader picked.

**The creature step is where it mattered most**, and it is the one whose seed was hardest to see: it arrived after the roster loaded rather than being there on push, so the screen visibly checked an animal a beat after opening. The creature is the product - it is named, raised over a fortnight, archived into a gallery and shared - and the seed handed whoever tapped through whichever animal happens to lead its theme. **The preselection carried in from the Gallery's "Raise this one next" survives on all three**, because that one is a choice the user really made, on the screen they came from.

**What survives on the creature step is the *re-resolution*, which is a different job** and easy to delete by accident along with the fallback: the loaded roster is what drops a preselection the catalog no longer ships (a stale id would otherwise stay checked with no row on screen), keeps a tap that landed before the list resolved, and normalises the selection to the catalog's own instance rather than the caller's copy. Only the `?? species.first` on the end of it went.

**Continue stays live and raises a line instead of being disabled**, which is the other half of the reversal. `.disabled(!canContinue)` was right while the seed existed, because "nothing chosen" was then a state only a cleared seed could reach and nobody ever saw it. It is now where every user starts, and a grey control that does not answer a tap is the least informative way to ask for a choice. The line sits **in the pinned bar, above the button** - the same place the paywall puts its own feedback line (§3.16), and for a sharper reason here: the bar is pinned *below* the scroll view, so a message anywhere in the scrolling content could be off-screen at the moment it is raised, which is the one thing a validation message may not be. It clears on the next choice.

**It is not red, and that is a measurement rather than a preference.** The paywall's line is red because it sits over a masked, opaque floor. This one sits over live water - and over the water it can actually appear on, the nothing-chosen backdrop, system red measures **1.10:1 to 5.19:1** across the Still Water stops in the two appearances, failing 4.5:1 at seven of eight stops and effectively invisible at the worst. The adaptive over-water style the rest of the flow's chrome uses measures **10.19:1** at the bar's own position in Light and **18.43:1** in Dark, because it takes its ink from the scene. So the emphasis is weight plus an `exclamationmark.circle.fill` glyph, which is also the rule the naming step's character counter already follows at its limit (§3.12), for the separate reason that this app does not tell the user off. **Do not "fix" this to `.foregroundStyle(.red)`** - it is the one change that would make the message unreadable on the screen it belongs to.

**The refusals are counted, because they are the only measurement of what the seed was worth.** `theme_picker_continue_blocked` and `theme_picker_journey_continue_blocked` fire when Continue is tapped with nothing chosen, both carrying `is_premium` and the scene one also carrying `theme` - scene rosters differ in size, and three journeys to choose from is a different ask from eight. Read them against `theme_picker_viewed` / `theme_picker_journey_viewed`, per tier. If the blocked rate is high, the seed was carrying more weight than this section credits it with and the honest fix is a first-run hint, not putting the answer back in the user's mouth. The naming step counts its own the same way (`theme_picker_confirm_blocked`), since its field stopped opening filled in with the species' name (§3.12).

**The steps no longer carry the attention pulse, and that is a reversal worth recording.** All four did, frozen to a static rim whenever the button was disabled. The reasoning for removing it is the same as onboarding's (Features §3.10): four screens in a row each ringing their one button is a drumbeat rather than a cue, and on a step whose CTA is already the only thing to do, a ring pointing at it adds nothing. The pulse then marked only *where to begin* - the paywall - until it came off that too (Stack §3.1.1). **A consequence: `reduceMotion` is gone from all four `*ContinueBar` / `*ConfirmBar` views**, since the pulse was its only consumer there; the water backdrop keeps its own. None of the four disables its button any more: each raises a line in the bar instead, the naming step's once its field stopped opening filled in (§3.12); see the paragraphs above.
**Each step's title is an inline navigation title, and that is worth stating because it used to be the opposite.** The title lived in the scrolling content as a `largeTitle` for a real reason: `toolbarColorScheme` - what `sceneOverlayNavigationBarStyle` drives - does not recolour a **large** nav title, which stays black over dark water. It does recolour an **inline** one, together with the back chevron. So the content title was buying legibility at the price of a ~53pt block on a screen whose content already overflows every phone. Inline gets the legibility for free, returns the space, and puts the title where the HIG expects it. **Do not "restore" a large title over the water** - it is the case the whole `sceneOverlay*` family exists to work around.

One consequence to know: the picker snapshot baselines render `*ScreenContent` directly and a `NavigationStack` toolbar is not in that capture (Conventions §13.2.1), so the screen titles are no longer covered by any snapshot. They are static localized strings with no state, so the exposure is small - but a title regression is now a manual or e2e catch, not a baseline one.
**The species step colours the row itself, and drops the thumbnail tile.** It is the one step where the water cannot differentiate anything - theme and journey are both already picked, so all 3 to 8 rows share one scene, and a tile of that water would be a square of the backdrop drawn on the backdrop. Each row instead carries its species' own **`Species.rowTint`**, washed over the same clear glass the other steps use, with the grey 56pt tile removed and the sprite sitting directly on it.

**It is a wash and not a fill, and that is a requirement rather than a compromise.** The whole flow is built on water the user can see moving; a solid row is a hole punched in it. `Species.rowTintOpacity` is set for how much scene still reads through, so the particles keep drifting behind the row. An opaque version was built first and is exactly what this rule exists to reject.

**The tint is authored, not sampled, and that is a measured result.** Sampling each hero's dominant hue was tried first across all 32: the catalog is warm-toned cartoon animals, so within a theme the hues collapse - **goldfish 28°, guppy 27°, betta 8°**, the free tier's entire roster on one colour, and every theme held a pair under 1.5° apart. Complementing them collapses too, because the complement of a cluster is a cluster. So the tint identifies a row without describing the animal - a tag colour.

**Three rules produce the 32 colours, and each is load-bearing.** An **even hue ring per theme**, so no two rows on one screen can be close (the tightest pair in the app is 45°, Amazon's, which has eight species to fit). The ring is **rotated so each creature lands away from its own colour** - without it the goldfish drew an orange row and vanished into it; every species now sits at least **44°** from its own dominant hue. And they are solved to **one luminance at a low fixed saturation**, landing in a 0.52 to 0.60 band, so the list reads as a set rather than a ladder - pale on purpose, since these are tints seen *through* a wash and the hue is what does the identifying.

**Light and Dark are identical, deliberately.** A tag colour that inverts stops being an identity - the goldfish row should be the same colour whenever you meet it. The row still darkens in Dark mode, because the tint is washed over glass and the water beneath it darkens; what stays fixed is the hue, which is the part carrying the identity.

**The tint is not what governs the row's contrast, which is worth stating because it looks like it should be.** Measured across every real theme-and-journey pairing in both appearances, the worst case for a row's label is **2.31:1 with no tint at all** - `moonlit-reef` in Light mode, whose gradient opens bright while `SceneOverlay` classifies the journey as dark and so puts white text on it. The wash moves that by about a tenth of a point at any strength between 0.3 and 0.7. **The water sets the floor and the tint is noise against it**, so `SpeciesRowTintTests` guards what the constant actually controls - that it stays a wash - rather than crediting it with a contrast floor it does not set. That 2.31:1 is a pre-existing condition on every over-water row in the flow, and the fix belongs on `SceneOverlay.brightInLightJourneyIDs`, not here.

**The tile went with it, and that trade is the open risk.** A creature needs a ground to be read against, and a translucent tinted row is a weaker ground than the grey tile was. It is clearly better on the bright journeys; on the near-black water of `deep-sea-descent` or `blackwater-night` a near-black anglerfish is the case to check on device. If it fails there, the answer is a light scrim behind the sprite alone, not the tile coming back. `SpeciesRowTintTests` holds the within-theme hue separation, the pin, the luminance band and the wash ceiling.

**Satoyama 里山 — the fourth theme, and the first non-ocean one.** *Satoyama* is the managed countryside mosaic where a village meets the hills: rice paddy, irrigation channel, farm pond and mountain stream, all shaped by centuries of human use. That mosaic is what makes the roster cohere — it is the only frame in which a garden koi and a mountain-stream crab plausibly share a theme, because a satoyama landscape genuinely contains both. It ships **7 species and 5 journeys**, all pickable from day one.

**Why it earns its price rather than reading as a reskin.** Every existing theme is blue-green water with fish in it; the three of them differ mainly by depth. Satoyama differs by *kind*:

- **Taxonomic range.** Five animal classes (crustacean, ray-finned fish, reptile, insect, amphibian) against every ocean theme's one or two. A user who has raised eleven fish gets a crab, a turtle and a firefly.
- **Colour space.** The theme gradient is **moss 77°** — 121° off Freshwater's cool green-blue and 63° off its nearest shipped neighbour of any kind, so the two green-ish themes can never blur in the gallery grid — and the five journey palettes take the warm / green / magenta half of the wheel that the ocean themes leave empty (see §3.8.1's palette audit).
- **A seasonal axis no ocean theme has.** Its journeys are spring blossom, summer firefly dusk, autumn maple and winter snow — a year rather than a depth. `petal-raft` and `snow-viewing` are the only pink and the only near-greyscale scenes in the app.

**The theme's identity colour is moss green, and it is a picker/gallery identity — not every journey's water.** `Theme.Satoyama.Stop1…4` tints the gallery cells and the theme card. Four of its five journeys ship dedicated palettes instead (§3.8.1), the same way the Tropical Reef journeys do.

**Amazon River — the fifth theme, and the second non-ocean one.** The frame is the **basin**, not the main channel: flooded forest, blackwater tributary, floodplain lake and storm-fed river, which is what lets a bromeliad-breeding frog and a river dolphin belong to the same theme. It ships **8 species and 4 journeys**, all pickable from day one — the largest species roster in the app.

**Why it earns its price rather than reading as a second Satoyama.** The two non-ocean themes are not the same move twice:

- **The largest roster, and the only mammal.** Eight species against Satoyama's seven, across four animal classes, including the app's only cetacean and its only elasmobranch. Where Satoyama's pitch is *taxonomic breadth*, Amazon's is **individual notoriety** — the piranha, the electric eel, the arapaima and the pink river dolphin are animals a user already has an opinion about before they open the picker.
- **A different axis again.** Satoyama's journeys are a **year**; Amazon's are a **day and a weather system** — flooded-forest daylight, an arriving squall, blackwater night, and lilies that open only after dark. Two of the four are night scenes, which no other theme has more than one of.
- **Four brand-new particle kinds, and the first set where every one carries real behaviour**: a seed that autorotates, rain that slants on the wind and falls as a braked drop leaving a bubble wake behind it, eyes that blink and hold position, and a petal that rocks rather than tumbles and comes in the flower's two nights at once. *(An earlier version of this line claimed Amazon as the first theme with no round particle. That stopped being true when `river-storm` became a real raindrop, whose `.rainstrike` is the round **bubble** of its wake. Behaviour, not outline, is what actually separates this set.)*

**The theme's identity colour is jungle green, and unlike Satoyama's it is *also* water.** `Theme.Amazon.Stop1…4` tints the gallery cells and the theme card **and** is the gradient the two daylight journeys render over — the Freshwater arrangement rather than Satoyama's, where every journey ships its own stops. Only the two night journeys get dedicated palettes.

**Its hue ramps are the flattest in the app, deliberately.** The usable green window is about 31° wide and the theme gradient already spends 10 of it, so a Satoyama-sized rotation would walk Stop1 into `dragon-gate`'s green or Stop4 into the Kelp Garden scene's. Amazon differentiates on **particles and rays**, not hue travel — which is exactly why all four of its kinds are new. Don't "give the journeys more progression" by widening the ramps; a catalog test fails if anyone does.

### 3.8.1 — Journeys (Journey ≠ Theme)

A **journey** is the scripted environmental story the user "swims through" while filling a tank. It is the **third axis** alongside `SpeciesTheme` (which biome family) and `Species` (which creature). Themes are the *family of biome* (Freshwater / Tropical Reef / Deep Sea / Satoyama); journeys are the *scripted experience inside* that biome — the per-segment scene shift the user sees as the steps bar fills.

**Per-tank bar density.** The steps bar's segment count is the **species's growth-stage count minus one** (`Tank.growthSegmentsPerBar`: one segment per stage transition - the creature starts at stage 1, so the bar fills exactly when it reaches its terminal stage, with no dead final segment), and the journey's scenery advances at the **journey's `segmentsPerBar`** (`Tank.stepsSegmentsPerBar`). Both are snapshotted into the `Tank` at creation and immutable for the tank's life. There is no global "segments per bar" constant - a 5-stage goldfish on a 5-segment Quiet Pond renders a **4-segment bar over a 5-keyframe scene**; a future 6-stage jellyfish on an 8-segment Titanic Descent would render **5 / 8**. The total tank effort (40k/50k/60k steps by ordinal) does NOT change with segment count - only the *granularity* of feedback varies. More segments = more frequent visual ticks toward the same total.

**Why journey ≠ theme.** Earlier drafts pegged the per-segment environment shift to `SpeciesTheme` directly, but that conflates two things that should be independent:
- A *theme* constrains the species roster and the high-level biome palette. Themes change rarely — Satoyama is the first added since launch.
- A *journey* scripts what the user sees segment-by-segment as they walk. Multiple journeys can exist within a single theme (a quiet pond and a koi pond are both Freshwater), and each journey can have radically different scenery — a future "Titanic descent" journey under Deep Sea sweeps the user past a wreck's bow, hull, stern, debris field, and seafloor in distinct keyframes; a "Quiet pond" journey under Freshwater is just a calm static scene.

**Scope.** Seventeen journeys ship — two for Freshwater, three each for Tropical Reef and Deep Sea, five for Satoyama, four for Amazon — all at `segmentsPerBar: 5`. Within each theme one journey is the canonical default (used to seed the picker's initial selection and as the render-fallback for any tank whose journey id fails to resolve); the others are alternate scenes reachable only via the picker:

| Theme         | Journey                            | Tier    | Authoring (gradient · hue ramp · particle kind · rays) |
| ------------- | ---------------------------------- | ------- | --- |
| Freshwater    | `freshwater-drift` *(default)*     | Free    | Theme gradient · 0/8/16/24/32/40° · `.bubbles` · no rays |
| Freshwater    | `quiet-pond`                       | Free    | Theme gradient · −12/−8/−4/0/4/8° · `.duckweed` as **drifting mats of floating fronds**, slower drift · no rays |
| Tropical Reef | `tropical-reef-swim` *(default)*   | Premium | **Dedicated turquoise palette** (`Journey.TropicalReefSwim.Stop1…4`) · 0/4/8/12/16/20° · `.baitfish` · no rays — a distant school over bright clear daytime water |
| Tropical Reef | `sunset-reef`                      | Premium | Theme gradient · 18/22/26/30/34/38° (warm gold) · `.salpChain` as **a slender nucleated tube**, slow drift · no rays — golden dusk |
| Tropical Reef | `moonlit-reef`                     | Premium | **Dedicated moonlit palette** (`Journey.MoonlitReef.Stop1…4`, luminous silver-blue → indigo navy) · 0/−3/−6/−9/−12/−15° (cool) · `.moonlight`, slow pulse · `.moonlight` rays — night |
| Deep Sea      | `deep-sea-descent` *(default)*     | Premium | **Dedicated twilight-zone palette** (`Journey.DeepSeaDescent.Stop1…4`, cyan-blue → navy) · 0/−2/−4/−6/−8/−10° · `.combJelly` in **three tints at once**, rising past you, which is what sells the descent · no rays |
| Deep Sea      | `bioluminescent-drift`             | Premium | Theme gradient · 0/−10/−20/−30/−40/−50° (cool/violet shift) · `.bioluminescence`, slow pulse, visible from day 1, in the same density band as Marine Snow · no rays |
| Deep Sea      | `marine-snow`                      | Premium | **Dedicated cold-slate palette** (`Journey.MarineSnow.Stop1…4`) · 0/−2/−4/−6/−8/−10° (near-neutral) · `.marineSnow` as **ragged falling flocs**, slow fall, visible from day 1 · no rays |
| Satoyama      | `dragon-gate` 登竜門 *(default)*      | Premium | **Dedicated green palette** (`Journey.DragonGate.Stop1…4`) · 0/−12/−24/−36/−48/−58° · `.whitewater` drawn as **巴 tomoe swirls** from keyframe 0 · `.twilight` rays |
| Satoyama      | `firefly-dusk` 蛍                   | Premium | **Dedicated purple palette** (`Journey.FireflyDusk.Stop1…4`) · 0/+3/+6/+9/+12/+15° · `.fireflies` · `.moonlight` rays |
| Satoyama      | `petal-raft` 花筏                    | Premium | **Dedicated rose palette** (`Journey.PetalRaft.Stop1…4`) · 0/+4/+8/+12/+16/+20° · `.petals` as **clumped rafts drifting sideways** · no rays |
| Satoyama      | `maple-fall` 紅葉                    | Premium | **Dedicated persimmon palette** (`Journey.MapleFall.Stop1…4`) · 0/−4/−8/−12/−16/−20° · `.leaves` · `.twilight` rays |
| Satoyama      | `snow-viewing` 雪見                  | Premium | **Dedicated warm-neutral palette** (`Journey.SnowViewing.Stop1…4`) · 0/−2/−4/−6/−8/−10° · `.snow` as **6-fold crystals** · no rays |
| Amazon        | `flooded-forest` igapó *(default)* | Premium | Theme gradient · 0/−1/−2/−3/−4/−5° · `.seedfall` as **autorotating winged seeds** · `.canopy` rays **NEW** |
| Amazon        | `river-storm` rios voadores        | Premium | Theme gradient · +4/+2/0/−2/−4/−6° (starts warm, crosses zero as the squall lands) · `.rainstrike` as **wind-slanted raindrops** over a broken surface, under occasional lightning, the catalog's only non-ambient layer · no rays |
| Amazon        | `blackwater-night`                 | Premium | **Dedicated indigo palette** (`Journey.BlackwaterNight.Stop1…4`) · 0/+1/+2/+3/+4/+5° · `.eyeshine` as **paired caiman eyes** · `.moonlight` rays |
| Amazon        | `night-lilies` vitória-régia       | Premium | **Dedicated violet→magenta palette** (`Journey.NightLilies.Stop1…4`) · 0/−1/−2/−3/−4/−5° · `.lilypetal` as **rocking obovate petals, white and rose at once** · no rays |

**The five Satoyama journeys are a year, not a depth** — and that is the axis no ocean theme has. `petal-raft` is spring, `firefly-dusk` summer, `maple-fall` autumn, `snow-viewing` winter, and `dragon-gate` is the theme's flagship myth rather than a season. Each ships its own dedicated four-stop palette (Satoyama is the first theme where *every* journey does), so `Theme.Satoyama.*` stays purely the gallery / picker identity green.

**`dragon-gate` is green, not red, and every reason for that is load-bearing.** The 登竜門 legend has a carp swim up a waterfall and become a dragon. The instinct is a red fire-breathing dragon, and it is wrong three times over: the **ryū is a water deity** (Ryūjin), the **青龍 Seiryū — the Azure Dragon of the East — is canonically blue-green and canonically spring**, and the fire-breathing red dragon is a European import. The mechanical argument is the decisive one, though: **koi is red-on-white**, so on warm water the theme's flagship species dissolves into its own background. The −58° ramp is what carries the myth — it lands on **gold at the crest**, which is exactly where the transformation happens.

**`dragon-gate` uses the existing horizontal swim.** The steps-driven motion is a lateral position shift in `CreatureSimulation`; the creature swims *upstream against the current* while the hue ramp and the particle switch carry the ascent. A true vertical axis would be a per-journey field the simulation reads — additive, addable later without touching the catalog, and deliberately **not** part of this work.

**`dragon-gate` is the cataract from its first frame, and it took two goes to get there.** The journey originally opened on a still garden pond — `.pollen` at keyframes 1–2, switching to the falls at 3 — which made it the only journey in the app to change particle kind mid-run, and the sole demonstration of a capability `ParticleConfig` had always had. Both cuts of that opening were wrong, for different reasons, and the second reason is the one worth remembering.

**Cosmetically**, the first version used `.bubbles` for the falls, so the whole journey drew the shared 12 pt circle — a dot for the pond and a dot for the waterfall — while every other Satoyama journey had a shape of its own. **Structurally** it was worse than that: *bubbles rise*. The carp climbs **against** the current, so a layer drifting upward moved with the fish and contradicted the one thing the journey depicts. Hence `.whitewater`: tapered streaks that fall past it, which is what makes the ascent read as an ascent. Do not swap it back for bubbles on the grounds that a waterfall is aerated — the direction is the point.

**Then the pond went too, and the reason generalises past this journey.** The keyframe is chosen from the *steps* fraction (`Journey.keyframe(atProgress:)`), so a phase confined to keyframes 0–1 does not survive past **30% of the steps bar — 12,000 of a tank #1's 40,000 steps.** The pond was therefore 30% of the journey and 100% of a new user's first impression, and it drew `.pollen`'s plain dot: the flagship Satoyama scene opened on the least distinctive frame in the theme and only became itself after twelve thousand steps. Whitewater now runs from keyframe 0, at the one particle density every scene is drawn at (Stack §3.1.1), so day one shows the falls in full.

**The rule to carry forward: an early-keyframe phase is a phase most users never see past.** Anything a journey wants to say about itself belongs at keyframe 0. Reserve later keyframes for deepening what is already on screen (the hue, the scenery), not for introducing it; the particles do not change across keyframes at all. The per-keyframe kind switch remains supported by the schema and by `makeKeyframes`' closure overload — it is simply no longer exercised by any shipped journey, so treat it as untested.

**`petal-raft`'s pink water is a stylisation, not an error.** Real 花筏 is petals rafting on green-brown water. Pixfin is a 2D cartoon and `tropical-reef-swim`'s turquoise is exactly as stylised; pink is the single most unclaimed slot in the app's palette space and makes the strongest paywall tile of any scene in the catalog.

**The petals themselves were drawing the wrong phenomenon, though, and that *was* an error.** 花筏 is the raft petals form **once they are on the water**; petals falling through the air are 花吹雪 — a different word for a different thing. The first cut dropped single petals downward, so the scene was a blossom blizzard wearing the raft's name. It now emits **clumps** (four overlapping petals merged into one silhouette by a single fill) drifting **sideways** with almost no sink, turning lazily rather than tumbling. Don't "fix" it back to falling singles.

**`.marineSnow` is deliberately not reused for `snow-viewing`.** Its `emissionAngleRange` is `.pi/8` with no lateral acceleration — a near-vertical column, which is right for detritus sinking through still deep water and wrong for wind-driven snowfall. Reusing it would also make Satoyama's winter journey and Deep Sea's abyss journey share an emitter outright, which is precisely the "reads as a hue variant" failure the per-journey particle rule exists to prevent. `.snow` gets `±.pi/2.5` and `xAcceleration 6`.

**Palette audit — why none of the six new palettes collide.** Measured off the shipped `.colorset` values at Stop2, against the ten palettes already in the catalog: **exactly eight of them sit inside a 45° arc (186°–231°)** — Freshwater 197°, TropicalReefSwim 188°, DeepSea 231°, DeepSeaDescent 209°, MoonlitReef 216°, MarineSnow 214°, StillWater 195°, OpenWater 202° — because everything before Satoyama is ocean. Only KelpGarden (142°) and TropicalReef (13°) sit outside it. Satoyama takes the warm / green / magenta half of the wheel the ocean themes leave empty: **Satoyama 77° · dragon-gate 93° · firefly-dusk 276° · petal-raft 340° · maple-fall 30° · snow-viewing 45°**. Every new palette clears its nearest shipped neighbour by **at least 17°**, and the theme gradient clears its nearest by 63°.

Two near-misses are worth recording so they aren't "fixed" later:

- **`maple-fall` 30° vs `Theme.TropicalReef` 13°** — 17° apart at Stop2, and closer still at Stop1 (36° vs 22°), which is the tightest pairing in the catalog. It survives on **saturation** (61% vs 37%) and, decisively, on **trajectory**: TropicalReef's four stops run 22° → 13° → **174° → 178°**, abandoning warm for teal halfway down, while `maple-fall` runs 36° → 30° → 19° → 10° and stays warm to the floor. They diverge exactly where a gradient is read.
- **`dragon-gate` reaching ~43° at its terminal keyframe vs `snow-viewing` 45°** — genuinely adjacent in hue, and **saturation barely separates them** (13% vs 7%, both low), so the honest separation is not colour at all. It is that `dragon-gate` only arrives there on the **final** segment, and arrives with the catalog's largest, fastest-tumbling particle (`.whitewater`'s tomoe swirls) under `.twilight` rays, against `snow-viewing`'s slow crystals and no rays. Momentary hue adjacency at one payoff frame between two scenes that share nothing else — not a duplicate.

**Palette audit, Amazon.** Three more palettes, measured the same way at Stop2 against the sixteen already shipped: **Theme.Amazon 124° · blackwater-night 250° · night-lilies 295°**. Each clears its nearest shipped neighbour by **at least 18°** — Amazon vs KelpGarden 142° (18°), Dragon Gate 93° (31°) and Satoyama 77° (47°); blackwater-night vs DeepSea 231° (19°) and firefly-dusk 276° (26°); night-lilies vs firefly-dusk (19°) and petal-raft 340° (45°). Two adjacencies are worth recording so they aren't "fixed" later:

- **`blackwater-night` Stop4 258° vs `firefly-dusk` Stop4 266° — 8°, the tightest pairing in the catalog.** They converge because both are the **floor** of their gradient, which is where hues run out of room. The separation is brightness rather than colour: V15 against V29, so the blackwater floor is roughly half as bright. They also belong to different themes, so the only surface that ever shows them together is the paywall's theme-palette tile.
- **`Theme.Amazon` Stop4 129° vs the Kelp Garden scene's Stop1 140° — 11°.** Adjacent in hue and nothing else: S70/V40 against S7/V96, i.e. a deep forest green against a near-white jade. They sit at opposite ends of both gradients, so the two never meet at a comparable brightness.

**After Amazon, only two windows remain wide enough for a fresh four-stop gradient: 46–74° (chartreuse) and 343–10° (rose).** A new theme from here either takes one of those or starts reusing an existing palette — which is not a disaster (two of Amazon's four journeys already wear the theme gradient) but it does mean the *next* theme's differentiation has to come from particles and rays rather than from colour.

**Eleven of the seventeen journeys now ship a dedicated four-stop palette; only six still reuse their theme gradient** (`Theme.<Biome>.Stop1…4`) — both Freshwater journeys, `sunset-reef`, `bioluminescent-drift`, and Amazon's two daylight scenes. The Tropical Reef trio is where the journey-palette schema was first exercised and Satoyama is where it became the rule. `tropical-reef-swim` ships its **own** dedicated four-stop palette (`Journey.TropicalReefSwim.Stop1…4`, a vivid turquoise) so the flagship daytime scene is distinct from the theme's gallery/picker identity color and reads as clear bright water; `moonlit-reef` has since been given its own luminous silver-blue → indigo palette (it originally borrowed the Deep Sea stops, which made it read as a recolor of the abyss); `sunset-reef` keeps the warm theme gradient. Deep Sea went the same way — `deep-sea-descent` and `marine-snow` each ship dedicated stops, leaving `bioluminescent-drift` as the only one of the three still on the theme gradient. Visual differentiation comes from the gradient choice + hue ramp + `ParticleKind` + light rays — **not** from density or speed, which are one standard shared by every journey at every step (Stack §3.1.1); the three Tropical Reef journeys deliberately use three different particle kinds (a schooling `.baitfish` / drifting `.salpChain` / silvery `.moonlight`) so they read as distinct scenes rather than hue variants, and the three Deep Sea journeys do the same (`.combJelly` / `.bioluminescence` / `.marineSnow`). The reef's flagship daytime scene paints `.baitfish` rather than bubbles: reefs have bait balls, and it was one of three journeys still drawing the plain shared dot — on *paid* content, which is the worst place in the app to look generic. A school also gives depth a rising particle cannot, since fish hold their depth and drift across, reading as *behind* the creature rather than in front of the backdrop. Satoyama pushes that furthest: five journeys, five dedicated palettes, five distinct particle kinds, four of which are new. **Amazon goes back to the Freshwater arrangement** — its two daylight journeys share the theme gradient and separate on ramp direction and particle kind alone (`flooded-forest` drifts down from 0°, `river-storm` starts warm at +4° and crosses zero as the squall lands), while only its two night scenes get dedicated stops. Every stop carries Light + Dark variants per the §3.4 audit — Satoyama added **24 `.colorset` entries carrying 48 colour values** (six palettes × four stops × two appearances) and Amazon adds **12 more carrying 24** (three palettes). Complex future journeys (Titanic, kelp forest, etc.) add further dedicated palettes plus the `Keyframe`'s already-optional `sceneryAssetIDs` / `parallaxLayerIDs` / `lightingHint` fields without breaking any of the seventeen.

**Species ship with biologically-grounded stage counts (3–7).** Most reef and freshwater fish have 5 visible stages (hatchling → fry → juvenile → sub-adult → mature). Some species have simpler observable lifecycles — guppies are livebearers with no fry stage (4 stages), and gulper eels have a famously simple visible lifecycle (3 stages: leptocephalus → juvenile → adult). Other species are genuinely complex — moon jellyfish progress through polyp → strobila → ephyra → young medusa → sub-adult medusa → medusa (6 stages); and moray eels and Japanese giant salamanders tie for the longest in the catalog at 7 stages (moray: yolk-sac larva → leptocephalus → transparent → pigmented → juvenile → sub-adult → mature). **The moray is the one ladder whose ids and display names diverge on purpose.** Its third and fourth stage ids are `glass-eel` and `elver`, which are *Anguillidae* fishery terms — a glass eel is the transparent stage arriving at the coast, an elver the pigmented one ascending rivers — and a moray is marine for life and does neither. The biology the sprites draw was always right (a transparent post-metamorphic eel, then the same animal pigmented and settled on the reef); only the borrowed names were wrong, so the localized strings were corrected and the ids were not. The ids cannot move: they are frozen once a species ships and they are the sprite-asset suffixes, and both `snowflake-moray-glass-eel` and `snowflake-moray-elver` have shipped art. Do not renormalise the display strings back onto the ids. Species with a distinct planktonic larval stage (blue tang, anglerfish, viperfish) get an extra "larva" segment between hatching and juvenile (5 stages but with `larva` in the middle). Satoyama widens the range without changing the rules — a direct-developing freshwater crab is the second 3-stage species, and the genji firefly is the first species whose ladder is a *complete metamorphosis* (egg → larva → late instar → pupa → adult) rather than a growth series. Amazon widens it again at both ends: a live-bearing river stingray is the third 3-stage species, and the mimic poison frog is the second complete metamorphosis, splitting the tadpole three ways because hind limbs emerge well before forelimbs. The reef's two later additions fill in the densities that theme was missing rather than the catalog's — the peacock mantis shrimp is the second 6-stage species and the first whose ladder opens on two *named* planktonic larval phases (pseudozoea → erichthus, the textbook pair for a gonodactyloid stomatopod), and the live-bearing blacktip reef shark joins the 4-stage set. Deep Sea's two additions do the opposite and add no new density at all, which is the constraint rather than a shortfall: the sea pig's five stages are the textbook echinoderm larval series (auricularia → doliolaria → pentactula) plus a growth pair, and the blobfish's four are coarse on purpose, since psychrolutid development is undocumented at depth and a speculative `larva` would have made it the third species in one theme drawing the identical ladder. The tank's central creature is always a moving inhabitant (fish, octopus, jellyfish, seahorse, mantis shrimp, shark, crab, turtle, salamander, firefly, ray, dolphin, frog, etc.) — never a static organism.

This means a tank #1 (40,000 steps) feels meaningfully different per species:
- **Gulper eel / octopus / freshwater crab** (3 stages → 2 segments) → milestones every 20,000 steps, two big punches
- **Guppy / squid / medaka / pond turtle** (4 stages → 3 segments) → milestones every ~13,300 steps
- **Goldfish / clownfish / koi / bitterling / firefly / etc.** (5 stages → 4 segments) → milestones every 10,000 steps (the default rhythm)
- **Jellyfish** (6 stages → 5 segments) → milestones every 8,000 steps, "lots of transformations"
- **Moray eel / giant salamander** (7 stages → 6 segments) → milestones every ~6,700 steps, the densest feedback rhythm in the catalog

Total tank effort is unchanged — only the *granularity* of feedback varies. The schema (per-species `growthStages: [GrowthStage]`, per-journey `segmentsPerBar: Int`) means future species or journeys with any segment count drop into the same code paths without changes.

The new-tank flow **includes a "Pick a scene" step** in v1.0, slotted between theme and species. The step is its own pushed feature on `TankNavigationStackFeature.Path` (mirroring `ThemePickerFeature`'s structure: state · action · `.delegate(.journeySelected(theme:journey:))`). **Nothing is preselected** - it was seeded with `JourneyRepository.defaultJourney(for: theme)` so Continue was reachable in one tap, and that seed is gone for the reason the theme step's is (§3.8). The step's *backdrop* still shows that default, which is the deliberate difference from the theme step: a biome has been chosen by the time the reader gets here, so its water is honest and the flow stays continuous, while the rows go on previewing each scene individually. Same-journey repetition is allowed across tanks (mirroring same-theme / same-species).

**Future complex journeys.** The `Journey` / `Keyframe` schema is forward-compatible for visually rich content:
- Each `Keyframe` carries its own gradient palette, hue shift, particle layer, scenery sprites, parallax background layers, and lighting hint. v1 default journeys author only the gradient + hue + particle fields; future journeys (Titanic, kelp forest, ancient ruins) author the full set.
- **Scene rendering is phased to match the content.** The creature (and the procedural far-plane depth layer) render in the SpriteKit `TankScene`; the journey's gradient/hue backdrop and the active particle layer render in the shared SwiftUI **`TankBackgroundView`** (`Sources/TankBackground/`) layered behind it — the same backdrop reused by onboarding, the new-tank-flow pickers, and the empty/active/completed tank (Stack §3.1.1). The remaining `Keyframe` fields are read into scene state but produce no nodes yet, deferred to v1.1+ alongside the journeys that populate them: `parallaxLayerIDs` and `sceneryAssetIDs` as depth/scenery sprite layers, and `lightingHint` via an `SKLightNode` + per-node lit textures. `Tank.decorPlacements` rendering returns only if decor ships (§3.13) — it stays `[]` and unrendered until then. So a richer journey is a content drop, not a rendering change.
- **`ParticleKind` now has eighteen cases** — `.bubbles`, `.marineSnow`, `.bioluminescence`, `.moonlight`, the abyss's `.combJelly`, the reef's `.salpChain`, the pond's `.duckweed`, Satoyama's `.fireflies`, `.petals`, `.leaves`, `.snow` and `.whitewater`, `.baitfish` on the flagship reef, Amazon's `.seedfall`, `.rainstrike`, `.eyeshine` and `.lilypetal`, and the empty tank's `.driftingCreatures` — the only one belonging to no journey at all. **Four of the first ten are round** — `.bubbles` on the shared dot, three on the glow — and Amazon nearly made a clean sweep of non-round shapes before `river-storm` became a real raindrop. `.rainstrike` is the **bubble** of that rain's wake, and a bubble is round on purpose. Note the falling *drop* is not: it is a teardrop, and it is a sprite rather than a particle, so it is outside this count entirely. Satoyama missed the same sweep because `firefly-dusk` is a glow blob. **Adding a case is safe, and the reason is not "we declared them up front."** A `ParticleKind` value is **never serialized into any persisted store**: tanks and archived records persist only their journey `id` (`Tank.journeyID` / `GalleryRecord.journeyID`), and the journey — with its keyframes' particle configs — is re-resolved from the bundled catalog at render time. So an archived tank decodes fine after a new kind ships; the raw values only ever live in the in-memory catalog. `.moonlight` was added post-v1 on exactly this basis, and Satoyama's four followed it. *(The seven-then-eleven count and this rationale supersede an earlier note here that claimed six cases and credited the safety to up-front declaration — that reasoning would have made every new kind look like a migration risk it isn't.)*
- Journeys are **stored by id**, not by value. `Tank.journeyID` and `GalleryRecord.journeyID` are stable string references resolved at render time from the bundled catalog.
- **Permanent registry rule:** once a journey ships and a tank references its id, that journey's catalog entry must remain in the bundle forever, even if we discontinue selling it. To retire a journey, remove it from the picker but keep the data - existing tanks and archived records keep rendering.

**Monetization opportunity.** Journeys are a natural fit for the subscriber catalog: each new journey is fresh content for paying users without expanding the species or theme catalog. The baseline eight (two Freshwater, three each Tropical Reef and Deep Sea) are joined by Satoyama's five, all premium; further complex premium journeys (Titanic, kelp forest, etc.) can drop as a subscriber benefit without disturbing existing tanks. The free tier retains both Freshwater journeys (`freshwater-drift` + `quiet-pond`) as a complete experience.

**Satoyama and Amazon are the sharpest paywall content the catalog has.** Satoyama nearly doubled the paid species roster (11 → 18) and added five journeys at once; Amazon takes it to **25 paid species and seventeen journeys** (29 since the reef's and Deep Sea's two later additions apiece), and neither reads as another shade of blue water on the paywall's wall of creatures (§3.16), where every tile is its creature's own biome's water. `petal-raft`'s pink and `firefly-dusk`'s purple are joined by `night-lilies`' magenta and `blackwater-night`'s near-black - palettes that look nothing like the free tier. Amazon also brings the wall's **most recognisable animals**: Satoyama's pitch is taxonomic breadth, Amazon's is that a piranha, an electric eel and a pink river dolphin need no explaining.

### 3.8.2 — Journey ambient audio

Each journey carries its own **ambient soundscape** — a quiet, looping audio bed that plays on the Home tank scene while the user fills that journey's tank. Like the visual keyframes, audio is a **per-journey** axis: the soundscape matches the journey's mood (gentle pond, bright reef, abyssal hush), not the theme or species.

**The mood target — calm attention without pull.** A room you're glad to walk into, not a piece you sit down and listen to; Eno's brief for *Music for Airports* — *as ignorable as it is interesting* — is the standard. Three product facts constrain this harder than taste does, and each rules something out:

- **Sessions are seconds long, dozens of times a day, across a 5–10 day tank.** The bed is entered from a random point and heard for ten seconds, hundreds of times per tank. So it must be **re-enterable, not narrative** — no arc, no hook, nothing memorable enough to become irritating on the fortieth hearing. A melody you can hum defeats a loop heard this often. This is also why the loop is 28 s and not three minutes.
- **It is opt-in and off by default** (below). Anyone hearing it *chose* to, which buys real licence: the bed can carry instrumentation and character rather than being wallpaper, and it does not have to apologise for existing.
- **The app has no streaks, no timers and no guilt** (§5 principle 1). So the audio must never imply pace — no beat, no pulse, no build. **A tempo is a deadline.** The measured tempo confidence of ≈0.03 on every shipped Satoyama loop is therefore an on-message result, not merely a technical one.

**Satoyama's frame is 物の哀れ (mono no aware)** — the gentle awareness of transience, beautiful *because* it is passing. It is the native aesthetic for a set of journeys that are a year, and it happens to describe the product mechanic exactly: a creature matures, leaves the tank for the gallery, and you begin again. **Transience with no loss** is §5 principle 1 restated as a feeling instead of a rule. Two further concepts do real work: **間 (ma)**, where the space between notes is content rather than absence, and **幽玄 (yūgen)**, suggestion over statement.

**Ma is in genuine tension with a loop's need for continuity, and the recipe resolves it: space at the phrase level, continuity at the bed level** — sparse koto over a sustained pad. That is not a compromise between the two, it is the only arrangement that gets both.

| Journey | Season | Mood | The feeling in one line |
|---|---|---|---|
| `petal-raft` 花筏 | spring | tender, bittersweet | beautiful because it is ending |
| `firefly-dusk` 蛍 | summer | warm, hushed, magical | held breath in the dark |
| `maple-fall` 紅葉 | autumn | golden, nostalgic, settled | contentment, not longing |
| `snow-viewing` 雪見 | winter | still, clear, spacious | restful appreciation — 雪見 is a *leisure* activity, not a hardship |
| `dragon-gate` 登竜門 | — the myth | reverent aspiration | calm striving, going somewhere |

**`dragon-gate` being the only one with forward motion is deliberate** — it is the theme's flagship story rather than a season, and it is the default journey, so it is the one a new Satoyama player hears first.

**Amazon's frame is different, and it has to be: Satoyama is about TIME, Amazon is about PLACE.** Satoyama's five journeys are a year and its feeling is transience. Amazon's four are a day and a weather system, so borrowing a passing-time frame would make the second non-ocean theme an emotional recolour of the first. Its frame is **immersion — being small inside something enormous and alive that is not paying attention to you.**

**That maps onto the product at a different level, and a kinder one.** Satoyama's transience mirrors the *tank* cycle: a creature matures, leaves for the gallery, you begin again. Amazon's immersion mirrors the *session*: you open the app for ten seconds and the place was already going on before you arrived and continues after you close it. For an app with no streaks and no guilt, "the world does not need you, it simply is, and you are welcome to visit" is worth encoding deliberately.

**The obvious frame is *saudade*, and it is the wrong one.** It is the famous Portuguese untranslatable, so it looks like the natural counterpart to mono no aware — but it is longing for something absent, which is both too close to Satoyama's register to distinguish the two themes and quietly at odds with the no-guilt principle. It is also coastal and urban in origin (fado, bossa nova) rather than anything to do with the forest. **Reject it.** Where a second concept is wanted, reach instead for **o encantado** — the Amazonian belief that the river is *inhabited*, that the boto becomes a man after dark. That is native to the basin, it is about presence rather than absence, and the boto is literally in the §3.7.1 species roster.

**The tension unique to this theme: the rainforest is the densest sonic environment on earth, and the bed must not be busy.** A loop heard hundreds of times per tank cannot be crowded, so teeming abundance has to be conveyed as **depth rather than activity** — low-end weight and wide sustain, not many events. The shipped beds bear this out, measuring around 582 Hz brightness with roughly 15 dB more sub-bass than Satoyama's: enveloping rather than eventful.

| Journey | Time | Mood | The feeling in one line |
|---|---|---|---|
| `flooded-forest` igapó | midday | hushed, cathedral, suspended | standing inside something that does not notice you |
| `river-storm` rios voadores | weather | elemental, immense, calm | weather as a fact, not an event |
| `blackwater-night` | night | close, warm, watchful | you are not alone, and that is fine |
| `night-lilies` vitória-régia | night | tender, marvelling | something enormous being gentle |

**Two of the four are night scenes — more than any other theme has — so the night pair must not converge.** `blackwater-night` is *watchful* (the eyeshine of §3.8.1's `.eyeshine` particles, something looking back); `night-lilies` is *tender* (a flower the size of a table opening in the dark). Same hour, opposite postures.

**Three traps specific to Amazon, on top of the four universal ones above.** *Menace* — the basin comes with piranhas, caimans and storms, and it is easy to slide into a documentary danger cue; §5 principle 1 forbids it, so the register is awe, never threat, and `river-storm` and `blackwater-night` are where the risk lives. *Adventure* — jungle-expedition drums and a narrative arc, which is a tempo and a story, both already ruled out. *Rainforest relaxation* — pan flute, rain and bird calls, the cliché; note this one has to be fought in the **negative prompt**, since a rainforest or storm prompt actively pulls field-recording SFX into a music-only bed.

**Four things the bed must never be.** *Triumphant* — `tank-complete.m4a` owns the payoff, and these are the daily state, not the reward. *Sad* — wistful is not mournful, and an app that sounds sad when you open it is punishing you. *Zen-spa* — temple gongs and pan-Asian wellness drone; satoyama is a specific worked countryside, not a meditation app. *An earworm* — see the re-enterability constraint above.

**Mode carries mood, but naming a mode in the prompt only half-works — measured, 2026-08-25.** `petal-raft` and `firefly-dusk` first shipped in **yo**, the bright semitone-free pentatonic, which is the *festival* scale and wrong for a bittersweet blossom and a hushed night. (The iconic cherry-blossom sound, *Sakura Sakura*, is the dark **in** scale, whose semitone off the root is the ache.) Both were regenerated asking explicitly for hirajoshi and for the in-scale. The outcome split:

- **`petal-raft` moved, and shipped dark.** Its in-scale take is **A minor** where the bright one was G major, and it carries a **real semitone (B–C)** where the bright one had none — the bright take's note set was C D E G A, *identical to `dragon-gate`'s*, which is what the mood audit predicted. It is also the best-looping file in the whole catalogue (96% continuity, a 0.40 dB wrap).
- **`firefly-dusk` did not move.** Both dark takes still read major, and the previously-shipped take already carried semitone content, so the mood question came out inconclusive. Its hirajoshi take ships anyway, on **loop quality rather than mood** — 70% continuity against 62%, and a 1.30 dB wrap against 3.40 dB.

**`maple-fall` then confirmed the same thing from the opposite direction — and separated warmth into two axes.** It had shipped in the catalog's darkest mode (insen), which overshoots "golden, nostalgic, settled" toward melancholy, so it was regenerated asking for **yo** with the negatives inverted (negating *minor key, melancholy, sad, dark, cold* rather than *major key*). The split was clean:

- **Timbral warmth landed hard.** Spectral centroid fell from 1097 Hz to 998 Hz on the shipped take and to 687 Hz on the heavier alternate, with bass-and-sub energy rising from 11.5% of the spectrum to 25.6% and 44.9%. Asking for "a deep warm string pad rich in low mids" works exactly as written.
- **Modal warmth did not land at all.** Neither take reached the semitone-free yo; both came back with *more* chromatic content than the take they replaced. The shipped one survives that because its chromatic notes are weak decoration (C♯ and D♯ at ~0.14) over a consonant D–A–G core, where the alternate's C♯ is genuinely prominent (0.361) and reads as tension.

**So warmth is two independent levers, and only one of them answers to prompting: timbre is reliable, mode is not.** When a journey needs to feel warmer, reach for register and low-mid weight first — that is the lever that actually moves.

**The lesson for future prompts: a scale name is a weak lever, and "major key, cheerful, festive, upbeat" in the negative prompt is a stronger one.** Do not put "bright" in the negatives — it darkens the *timbre* and returns a muffled bed rather than a darker mode. And do not trust a pentatonic template fit to tell bright from dark: **yo, the major pentatonic and the minor pentatonic are one note set at three different tonics**, so judge darkness from semitone count and detected key instead (`audio/japanese_scale.py` documents this).

**One convergence worth knowing: what makes these sound Japanese is the same thing that makes them sound undemanding.** A pentatonic mode with its semitones suppressed has **no leading tone and no dominant-to-tonic pull**. Western functional harmony manufactures wanting-and-then-arriving; a pentatonic mode simply *is*. So "no goal pressure" is encoded in the scale itself rather than layered on top of it — which is why the §3.8.2 authoring notes treat modality, not instrumentation, as the thing to measure.

**One loop per journey, but not one recipe.** Every soundscape ships as a **single seamless, gapless loop** (`<journeyID>.m4a`) — the app plays one file and there is no runtime layer mixing. (Shipping layers separately for runtime rebalancing or a "music off, water on" split was considered and rejected for v1 simplicity.) What goes *into* that one file splits by theme:

- **The eight marine journeys are two layers** — an **environmental SFX bed** (water, bubbles, current) plus a **musical pad** — mixed and balanced at authoring time. The balance is per-journey and ranges widely (the pad sits anywhere from 12 dB under the water to 12 dB above it), so it is auditioned per scene rather than fixed.
- **Satoyama's five and Amazon's four are music only.** No water bed, no environmental layer.

**Satoyama's music-only cut is a deliberate departure, and it suits the theme's own argument.** Satoyama is the first non-ocean theme, and its pitch (§3.8) is that it differs from the ocean themes *by kind* rather than by depth — five animal classes, a seasonal axis, the warm half of the colour wheel. A water bed under all five would have undone that in the one dimension the user hears: every journey in the app would still open on moving water. A seasonal scene is instead carried by an instrument — koto, shakuhachi, sustained strings — which is what makes 花筏 sound like spring rather than like the reef with a different filter on it.

**Amazon is music-only too - except `river-storm`, which is the one exception in the theme and now the one exception in the catalog.** Satoyama's music-only cut has a positive argument behind it: a season is carried by an instrument. Amazon's was consistency, and `river-storm` was always the scene that argued against it, because it genuinely *is* rain. It now ships a **rain bed with no music and no thunder** - the thunder having moved out to a one-shot fired on the lightning (below), which is what let the rain come back up to the catalog's own level. The other three Amazon journeys stay music-only. If those beds ever read as thin against their scenes, this is the first thing to revisit.

**`river-storm`'s thunder is a one-shot synced to the lightning, not part of its loop, and the reason is a measurement rather than a preference.** Inside the loop the thunder was a pure sub-bass rumble - over the rain it measured **+31 dB below 80 Hz and 0 dB above 800 Hz** - and since phone speakers roll off hard under ~500 Hz, filtering the pair to what a phone actually reproduces put the thunder **19 dB *beneath* the rain**. It was not too quiet; on the device most people use it was not there. Boosting it does not fix that (an earlier pass had already added +8 dB), so the thunder was regenerated with a real 300 Hz–4 kHz crack and moved out to a `SoundEffectService` one-shot. Three cues - a sharp crack, a rounded clap, a long rolling peal - are chosen per strike so an ~8 s flash interval does not become one identical clap on a timer. Stack §3.1.1 has the scheduling and the gates; Stack §3.5 has the mastering rule, which is the part not to undo.

**Two consequences worth stating.** The loops are loudness-matched on their **integrated** reading, so carrying one big low-frequency event was costing the rain 2.91 dB of level to keep the file at −29.3 LUFS - meaning the rain is now 2.9 dB louder than it shipped, without being touched. And a strike on a **completed** tank flashes without thunder on purpose: the bed has switched to the celebration loop by then, and a thunderclap over *"Tank complete!"* would trample the payoff.

**What keeps the two non-ocean themes apart is instrumentation, not mode.** Satoyama is koto and shakuhachi carrying a *year*; Amazon is **nylon-string guitar and low wooden flute over humid pads**, carrying *a day and a weather system*. Measured against `dragon-gate`, the Amazon beds are **582 Hz brightness against 790 Hz and roughly 15 dB more sub-bass** — dark and enveloping where Satoyama is airy. Two things are deliberately excluded: **pan flute** (Andean rather than Amazonian, and heavily cliché) and every **Brazilian rhythmic idiom**, since a beat would break the no-tempo rule above. Per-journey moods: `flooded-forest` hushed and cathedral-like, `river-storm` elemental but calm, `blackwater-night` close and watchful, `night-lilies` a quiet marvel.

**The consequence to hold on to: with no SFX bed, the music is the only layer, so the continuity rule moves onto it.** A sparse bed seams at the loop point, and the marine journeys could hide a thin pad behind dense water. Satoyama cannot. Every Satoyama prompt therefore carries explicit *continuous / sustained / no gaps / no silence* language, and every candidate is measured for it before baking (§3.8.2's density diagnostic) rather than judged by ear alone.

**Opt-in, off by default.** Audio **never auto-plays.** This extends §5 principle 5 (*notifications must earn attention*) to sound: a habit tracker opened briefly and often, in quiet or public settings, must not surprise the user with audio. The soundscape is silent until the user turns it on.

**Two controls, one switch.** A small **speaker toggle in the bottom-right corner of the tank scene** is the primary, discoverable control — sound flips on/off right where you hear it. A **Sound row in Settings** (§3.17) mirrors it. Both read/write a single `soundEnabled` preference, so flipping either updates the other.

**Analytics: each control tracks its own event, both carrying the state the tap lands on** — `tank_sound_toggled` from the §3.15 pill and `settings_sound_toggled` from the Settings row, each with `enabled` (true when the tap turns sound *on*). Two ids rather than one shared event with a `source`, matching how the share action is already split per surface (`tank_completion_share_tapped` / `gallery_share_tapped` / `progress_share_tapped`); the on/off rate is the union of the two. Since audio is opt-in and off by default (below), these were the only measurement of whether anyone turns it on at all — the pill and the row were both silent until v1.0's fix. **They count flips, though, not listeners**, so `tank_viewed` carries the standing state as `sound_enabled`: the share of tank views with sound on is what says whether anyone is actually listening, and no number of toggle events can be summed into it (a user who turns it on once and leaves it on contributes one flip and hundreds of sessions).

**Respectful playback.** Audio uses the iOS `.ambient` category with `mixWithOthers`: it **obeys the hardware ring/silent switch** (a muted phone hears nothing even with the toggle on) and **mixes with other apps' audio** (never interrupts the user's music or podcast). It plays only while the tank scene is visible and the app is foregrounded; it stops on backgrounding or switching tabs.

**Consistent loudness.** All journey loops are loudness-matched so moving from one tank to the next never jumps in volume — every shipped loop measures **−29.3 LUFS integrated over exactly 28.0 s**. This is what makes the music-only Satoyama cut safe to sit beside the water-led marine ones: the layer recipe changes, the level does not. Match on *loudness*, never on peak — a deep-sea rumble and a bright koto at the same peak are nowhere near the same perceived volume.

**Status.** **All seventeen journeys ship with audio.** The eight marine ones are a water bed plus a pad; Satoyama's five and Amazon's three night/day scenes are music only; `river-storm` is a rain bed alone, with its thunder as a synced one-shot rather than a layer. Sound is **not paywalled** - it's available on every journey the user's tier can reach. (A missing file degrades to silence rather than crashing, so a future theme can ship its scenes before its loops.)

**Centre the stereo balance in the bake — a generated bed can arrive lopsided.** `flooded-forest` came back **3.31 dB louder on the left**, far outside the ±1.3 dB the rest of the catalog sits in and plainly audible on headphones for a bed that is supposed to sit *around* the listener rather than beside them. The correction is a **static per-channel gain**, which is loop-safe for exactly the reason the loudness match is: it does not vary over time, so it cannot move the two sides of the seam relative to each other. It equalises level only and does not fix phase. Apply it *before* the loudness match, since centring shifts overall level slightly. All four Amazon loops measure 0.00 dB L−R after it.

**A loose seam is usually WHERE the loop was cut, not what the music is doing — check that before regenerating.** `snow-viewing` shipped with a 3.99 dB level jump across its wrap. The instinct is to blame the take, but the crossfade already guarantees sample-continuity at the join (head and tail are source-consecutive), so a loose seam is never a click: it means **the 4-second region being faded out sits at a different level from the one being faded in**, heard as a swell or dip across the join. That is a property of the window, and every bake had been hardcoded to the same arbitrary `--start 6.0`. Simply moving that one take's window from 6.00 s to 11.00 s took it from **3.99 dB to 0.09 dB** with no regeneration at all. `bake_music_loop.py --auto-window` now searches for it.

**The search verifies by baking rather than predicting, and it has to.** Ranking candidate windows on raw source levels is only a proxy — it is measured before the crossfade and the normalising gain — and it does misfire: on `petal-raft` the proxy promised 0.24 dB and delivered 0.71 dB, *worse* than the window it replaced. So the search shortlists on the cheap score, then actually bakes the top few and measures the real head-versus-tail delta. Across the four non-locked journeys that took every seam to **≤0.31 dB** and pushed three of them into the dense band, from bakes that had ranged 0.40–3.99 dB.

**The window search optimises CONTINUITY subject to an inaudible seam — not the smallest seam.** This correction matters more than it sounds. A level change under about 1 dB sits below the threshold at which the ear registers it as a change at all, so once a window is inside that band, shrinking the seam further buys nothing measurable to a listener — while the continuity it costs is genuinely audible. Chasing the minimum verbatim took `firefly-dusk` from a 0.31 dB seam at 82% continuity to a 0.02 dB seam at **67%**: a real loss traded for an inaudible gain. With the objective corrected, all four non-locked journeys land **dense with sub-1 dB seams** simultaneously.

**The search must also be exhaustive rather than shortlisted.** An earlier version ranked candidates by the cheap proxy and baked only the top six. On `dragon-gate` that shortlist missed the best window entirely — an exhaustive sweep of 135 start-and-crossfade combinations later found the shipped cut sitting at **rank 33**, with a 0.00 dB / 100%-continuity window available at `start 10.0 / xfade 6.0`. Probes cost roughly 0.3 s and a 45 s master yields well under a hundred, so exactness is a few seconds of wall time. Do not reintroduce a shortlist.

**Separately, "absolutely steady, unwavering, no swells, no crescendo, the same level from beginning to end" is the single most effective phrase found for loop-safety** — now confirmed on three separate journeys, taking `snow-viewing` from 57% to 98% continuity, `dragon-gate` to 100%, and `night-lilies` from 62% to 94%. Pair it with `sparse, gaps, pauses` in the negative prompt. Unlike the scale-name lever, this one reliably lands, because it asks for a measurable *dynamic* property rather than a musical abstraction — so reach for it first whenever a bed measures thin.

**`snow-viewing` was predicted to be the seam risk of the five, and it measured as exactly that.** The reasoning was written down before the audio existed: the quietest journey wants the sparsest bed, and sparseness is what failed the first `quiet-pond` and `freshwater-drift` bakes. It held. Across ten Satoyama candidates the density diagnostic — the share of 100 ms frames within 12 dB of the loudest — put eight in the dense band and left `snow-viewing`'s instrument-forward take at **57%**, the only candidate anywhere near the ~50% mark where a seam becomes audible, and with the widest level jump across the wrap (4.1 dB) of the ten. Its pad-forward take measured 80% and 2.5 dB and is what ships. **The general lesson is that "quiet" and "sparse" are different requests, and only the second one seams** — a scene can be as quiet as it likes provided the quiet is *continuous*. Prompt a hushed journey for a sustained, unbroken texture at a low level, never for near-silence with events dropped into it.

*(This supersedes the pre-authoring note that specced all five as water beds — muffled flow under ice with a 鹿威し accent for `snow-viewing`, falling water for `dragon-gate`, a summer-night bed for `firefly-dusk`, still water for `petal-raft`, wind and leaf rustle for `maple-fall`. Satoyama went music-only instead, per the note above.)*

### 3.9 — Creature gallery

- **Source:** SG "collect fully bloomed plants in your digital gallery" (proven engagement loop) plus **the steps-garden precedent's Field Guide**, whose structural move Pixfin adopts: *a cell is a species, not an instance*, grouped into sets with a completion count, with the uncollected slots visible.
- **The grid is the bundled catalog, not the roster.** Five sections in `SpeciesTheme.allCases` order (Freshwater 3 · Tropical Reef 7 · Deep Sea 7 · Satoyama 7 · Amazon 8 = **32 cells**), each cell one species, joined against the user's archived records by the pure `SpeciesCollection.make(catalog:records:)` in `Models`. Every species has a slot from the first launch; raising one fills it.
  - **Why the axis was inverted.** The original design was a flat, unbounded grid of one cell per archived creature. It answers *"what have I raised?"* and nothing else — it cannot answer *"what is there to raise?"*, so it has no set to complete, no place to show the 29 paid species, and no reason to reopen once you have seen your creatures. The completion frame is what turns a scrapbook into a set, and it doubles as a permanent, interactive version of the paywall's species-roster pitch (§3.16).
- **Cell states** - both drawn on the same theme-tinted tile (the 4-color `Theme.<Biome>.Stop1…4` gradient at 0.5 over clear glass), so the grid reads as one set rather than two lists stacked:
  - **Collected** — the matured sprite at full strength, **in the colour morph of the most recent raising** (§3.7.1) where that one wore any, the species name below, and a `×N` badge once the species has been raised more than once. A morph changes only what the cell *shows*: it adds no cell, fills no slot, and moves no number in the completion header. The consequence worth knowing is that collecting a species can now change the sprite as well as un-dim it, where the grammar used to be one silhouette at two opacities. VoiceOver still reads only the species and the count - the colour is a fact about a creature, and every roster row one tap in states its own.
  - **Undiscovered** — the same sprite dimmed. Deliberately **not** a blanked-out "???" tile the way the steps-garden precedent's is: Pixfin lets the user pick their species outright (§3.7.1), so nothing here is a secret, and you cannot want a creature you have never seen.
  - There used to be a third, **Locked**, for a paid biome on the free tier. Nothing past the hard paywall is locked, so every cell opens (§3.16).
- **Layout density:** 3 columns on iPhone, filling out to ~8 on iPad. Denser than the old creature grid because the point is seeing how much of the set is left. 32 cells is bounded and every sprite is a shared-atlas reference, so the Stack §5.3 runtime-memory rules hold by construction — no thumbnail cache.
- **`gallery_viewed` reports the roster that loaded, not the one before it.** The event used to fire from the tab's arrival, where the analytics closure runs *before* the base reducer - so it described whatever the previous load had left behind, which on a cold open is nothing, for every user, whatever their gallery held. A device log caught it two events apart: `records_count: 0`, then `gallery_species_tapped { raised_count: 6 }`, then a later report reading 54 species. The report now rides the resolved load, which also carries whether anybody was looking - a background refresh (below) reloads silently, because nobody arrived.
- **The grid reads a snapshot, so something has to invalidate it.** The roster is fetched through `galleryRepository` and held, rather than tracked live off `@Shared(.galleryRecords)` - which keeps the feature decoupled from the storage strategy and lets tests inject a fixed roster. Nothing invalidated it for a while, and the cost was not subtle: a creature archived mid-session was missing from the grid, and from every count `gallery_viewed` reported, until the app was relaunched (a device log showed `records_count: 0` on every open after a tank had demonstrably archived). Two things refresh it now, answering different risks. **`AppFeature` forwards the tank-completion delegate into a reload**, which is the cross-tab hook the navigation conventions prescribe and which lands long before the user can reach this tab - that ordering is what keeps the tab's own arrival report honest, since its counts are read before its reload resolves. And **returning to the tab reloads anyway**, so the grid converges on whatever the slice holds even if some future writer never announces itself; the read is an in-memory fetch, so the second one is close to free. Neither raises the loading flag: the grid already has a roster to draw.
- **Tapping a cell resolves two ways**, in the reducer (so the rule is unit-testable rather than living in the view):

  | Condition                            | Destination                                                                           |
  | ------------------------------------ | ------------------------------------------------------------------------------------- |
  | Species has no records               | **Species page** (§3.14's `SpeciesDetailFeature`), framed as something to go and raise |
  | Species has one or more records      | **The species roster** (below), whatever the count                                    |

  **A collected cell always opens the roster, a raising of one included**, and that uniformity is the rule rather than a consequence of one. An earlier cut skipped straight to the creature's entry when a species had exactly one record, on the reasoning that a list of one exists only to be tapped through. It cost more than it saved. Two cells that look identical — same tile, same sprite, no badge between them — landed on different *kinds* of screen, so the grid stopped being predictable. The header stating how many times the species has been raised was hidden from precisely the cell that would have said "Raised 1 time", which is a real fact about a set the user is trying to complete. The cost is one extra tap on a species raised once, which is the cheapest thing on the screen.

- **Species roster (the per-species creature list)** — reached from every collected cell. Every row is the same species, so its sprite, scientific name and growth ladder would be identical down the list. The identity is therefore stated **once**, in a header (theme-gradient hero + matured sprite + both names + "Raised N times"), and the rows carry only what actually differs between two raisings of one animal: **the name the user chose**, **the journey it swam**, **how long it took**, and **when it finished**. **Each row leads with a 36pt disc showing that creature at its terminal stage, in the colour morph it was raised in** (§3.7.1), and names the morph beside the creature's own name. Both, not one: the disc is what a colour morph is *for*, and the name is a proper noun with a history behind it rather than a caption for the picture. The disc carries its own fill, because the row's card is already `secondarySystemBackground` and the tancho is a white fish.

**A 3pt spine in the journey's palette used to lead each row instead, and the disc is what retired it.** It was there because the journey was the only visual axis that varied between two raisings of one species, back when the row deliberately drew no creature at all - the objection then being that a species raised five times canonically is five identical sprites. Morphs inverted that: five raisings in five morphs are five *different* fish, and rendering that difference as five words describes a colour instead of showing it. Once the creature arrived the spine became a second colour immediately beside it, competing with the thing the row now exists to show, and it was always the weaker of the two - two raisings on the same journey landed on the same tint, while the caption names that journey in words anyway. **The disc is drawn on every row, not only the morphed ones**: a ragged column where some rows have art and some do not is worse than a repetitive one, and a canonical creature still wants to show what it looked like.
- **Tap a row → the archived-creature entry** (`GalleryEntryFeature`) - the species's "did you know?" facts (§3.14), full per-tank stats (days, total steps), a growth-stage scrubber, and a **per-tank breakdown** - how the tank's walking spread across its days, as a per-day steps bar row (rendered through the shared `SharedUI.BarChartView`, which the Progress tab's Your steps draws too, §3.19) with the peak day highlighted, read from the `GalleryRecord.dailyEffort` series frozen onto the record at archival - plus the share affordance. Names are frozen at archive (§3.12), so the entry is read-only. **Optionally**: a "Re-render this tank" toggle that re-composes the full tank scene using bundled sprite atlases per Stack §5.3. Defaulted off in v1.0 (saves render cycles); revisit in v1.1+ if user feedback wants it.
- **Completed-tank screen (the at-the-moment payoff)** - distinct from the gallery's entry screen. Archiving is **automatic** at the completion instant (per §3.7.1 step 3); the completed-tank screen is the immediate post-archive payoff, shown in place on the Home tab (no separate pushed screen). It keeps the live tank scene under the sustained aquatic aura and surfaces the per-tank stats grid (days to complete · total steps, read from the just-archived `GalleryRecord`), a **Share pill** in the top-right pill row (§3.15), and the **"Start a new tank"** CTA. Like the active tank, this screen renders over the shared `TankBackgroundView` water scene with over-water glass chrome. The gallery entry is the *later, browsed* surface; the completed-tank screen is the *one-time, at-the-moment* surface. Both render from the same metadata-only record per Stack §5.3.
- **Shareable as image (TikTok funnel)** — the share affordance lives in **three places**, each rendering at share-time (never persisted). Every share puts **text + image** into the system composer: a localized caption naming the creature plus `#Pixfin`, so the composer opens pre-filled rather than blank. **No App Store URL rides along** — several share targets prefer a link over an attachment and would swap the card for a URL unfurl, and the card is the point; the install link lives in the profile bio and pinned comments instead. Cards render at **1080×1350 (feed)** for the in-app share sheet and Instagram carousels.
  - **Every creature card is drawn on the tank's own water**, not a flat biome swatch: the journey's gradient and hue shift, its light rays, and its particle field - a `petal-raft` tank shares as pink water full of drifting sakura clumps. The numbers are what the card *reports*; the water is what makes it recognisably the user's tank. An active card takes the journey mid-progress (matching the screen it was shared from), an archived one takes the terminal keyframe (the water its creature matured in). The particles are redrawn as a still `Canvas` field rather than the live SpriteKit one, because Metal renders blank offscreen - Stack §3.1.2 has the mechanism and the reasons it is not a look-alike. *(The roster card and the Progress tab's plan card keep their own backdrops - a roster spans every biome, so it belongs to no one journey, and the plan card draws a bar and a row of rings that want the tab's plain ground.)*
  - **Home screen** for the current in-progress tank - a Share pill in the §3.15 pill row, borrowed from the steps-garden precedent's home-screen Share button placement. Renders a **day-N progress card**, not the live tank scene: the day counter as the headline, the growth stage, the creature at that stage, today's steps, and the tank-cumulative total over the segmented steps bar. This is the card that makes the share loop *repeatable* - the completion portrait below is a trophy, postable once per finished tank, so it can only fire a handful of times a month; a progress report is postable on any day of any tank. Every number is passed in from the same values the Home tab's bar renders from, so the card can't drift from the screen. Today's steps is read from HealthKit at share time and dropped when unreadable (never shown as a false zero).
  - **Per-creature, from a species-roster row** (long-press → context menu → Share) and from the entry screen's toolbar. Renders a polished **creature portrait card** (large creature sprite + name + species + stats — TikTok-friendly aspect ratio). *(The grid itself has no per-creature share: a species cell can stand for several creatures, so it has no single portrait to offer.)*
  - **The whole roster**, from a Share button in the Gallery tab's toolbar — a **creature-roster card**: the lifetime creatures-raised count as the headline over a grid of matured sprites. Unlike a single-creature portrait this one *compounds* — it gets better the longer someone plays, which makes it the natural artifact for the collection loop. **The grid adapts to roster size** rather than capping at one density, because what the card is *about* changes with the count: a handful of creatures means the individual animals are the content (big sprites, names shown), while a hundred means the *quantity* is the content (names unreadable at that size, a dense wall is the flex). It picks the smallest column count that fits the whole roster and falls back to the densest legible grid (6 columns) when none does — past that the sprites stop being recognizable. An overflowing roster shows what fits while the headline keeps stating the true lifetime total, so the claim is never misrepresented. Hidden on an empty gallery: "0 creatures raised" is not a post.
- **Collection-progress header** at the top of the Gallery tab, in three tiers:
  - **Two large numbers** — *"11 / 32 species collected"* and *"1 / 5 habitats complete"*. This is the frame that makes the grid a set worth finishing.
  - **A nudge line** naming the biome closest to done — *"Closest · Tropical reef · 2 to go"* — the analogue of the steps-garden precedent's "Pack 1 milestone" reward hook, minus the reward economy Pixfin doesn't have. Every biome is a candidate. Disappears once nothing is closest.
  - **Two lifetime counts** — **Creatures raised** (counts duplicates, where the grid counts species) and **Days active** (lead-ins that climb from Day 1, avoiding the steps-garden precedent's harsh "Plants Grown: 0" framing).
    - **Both captions agree with the number above them**, which they did not until the same defect was caught on the copy of the days-active count the Stats screen used to open on: a fixed caption sits directly under a big "1" and is read *with* it, so a first-week gallery said "1 / Days active" and a first-ever creature said "1 / Creatures raised". German declines more than the noun (*Aktiver Tag* / *Aktive Tage*, *Großgezogenes Tier* / *Großgezogene Tiere*); the three CJK catalogs do not pluralise, so both of their forms carry the same word.
    - **Two top-level keys per caption (`.One` / `.Other`), not a plural variation — because Xcode refuses one here.** The obvious shape is a plural string whose value omits the placeholder, letting the count select a form it never prints: the number is already drawn above at its own size, so printing it in the caption too would show it twice. **The String Catalog rejects exactly that** — *"Plural variation requires referencing the number in the string. To maintain grammatical correctness for strings that do not reference the number of items, use separate top-level strings for one and greater than one"* — which is the sanctioned alternative and what ships. `StatPill` picks between them.
    - **That moves the plural rule into Swift, and the rule is English-shaped.** `value == 1` is CLDR's `one` category for `en`, `de`, `es` and `it`, and the CJK catalogs do not distinguish at all — but **French and Portuguese put 0 in `one`**, so an empty gallery reads *"0 Créatures élevées"* where those languages want the singular. Bounded to one value in two locales, and the alternative is a locale-aware plural-category lookup Foundation does not expose. Known deviation, not an oversight.
    - **This is the opposite arrangement to the Progress tab's Goals met count (§3.19), on purpose.** There the count lives *inside* the string, which makes it a legal plural variation, gets French's zero right for free, and lets `ja` and both `zh` put the label before the number. Here the count must stay outside the caption: these are half-width pills side by side, and a running phrase would wrap where a number over a caption does not. Same rule, two layouts, two mechanisms — and the Progress one is the better shape wherever the line has room for it.
  - **Lifetime steps was dropped from this header** in the collection rework. It is an activity total, the Progress tab (§3.19) owns activity, and activity pills under a completion frame read as two headers fighting. `GalleryStats` still carries it, so restoring it is a view change and nothing more.
- **Friendly first-run line** when nothing has been raised: *"Your reef awaits"* + *"Keep walking - your first creature is growing."* (The phrasing tracks the active metric set per §1's phasing, so sleep and mindful minutes widen it if and when they ship.) It is a **banner above the grid, not a replacement for it** - the grid always draws all 32 slots, so "empty" is a state of the roster, never of the screen.
- **Free tier cap: retired, and its code gone.** The Gallery kept a free user three creatures, with a banner stating the count (*"3 of 5 creatures kept"*) and a lock veil on the older rows of a species roster. Under the hard paywall it drew only in the seconds before StoreKit answered, and it went in 3.0.0 with every other lock (§3.16). Its rule is the one to keep if a cap ever returns: **a collected species never un-collects itself** - the cap withheld creatures, never a species, and anything the grid draws as collected must open a screen.

### 3.10 - Onboarding (a question tour)

**The tour asks before it sells.** It follows the shape of an AI calorie tracker's onboarding, captured on 2026-09-24 and called *the reference app* in the code's comments: questions whose answers are promised to the reader's plan and handed back on a results page, a loader that makes the plan look worked out, and two pages that make the free trial feel safe before the price. The picture tour it replaced in 3.0.0 was skimmed (a median of 1.3 to 1.7 seconds per pitch page), a third of its finishers (22 of 60) reached the price with no readable steps and nothing personal to show them, and nobody named a creature until after the price. **Length is not what converts; investment is.** A question cannot be skimmed, an answer that comes back later is the reader's own, and a creature the reader has named is one they do not want to leave behind. Pixfin can do this more honestly than the reference: its plan comes from the reader's real week (§3.7.3), its reminders are real, and it has a creature to name. A second reference app, the screen-time app Brainrot, whose onboarding was captured on 2026-09-25, gave the tour five additions - page one's turning phone, the meet page's bar, the companion's disc on the question pages, and the `rating` and `commit` pages before the price - and none of its guilt, invented numbers or exit discount.

**The pages** (`OnboardingFlow.pages`). The companion is chosen and named before any question, so every later page can say its name and the questions read as planning walks together.

|   # | Page                | Headline                                 | What it is                                                                         |
| --: | ------------------- | ---------------------------------------- | ---------------------------------------------------------------------------------- |
|   1 | `concept`           | Walk more. Grow a companion.             | A drawn iPhone turning through the tank, the plan and the Gallery                  |
|   2 | `companion`         | Who will you walk with?                  | The carousel of every creature (§3.16); tapping a tank chooses it                  |
|   3 | `naming`            | Name your companion                      | The companion swimming out of its tank, and its empty name field (§3.12)           |
|   4 | `meet`              | Say hi to {name}                         | The companion at its first growth stage, with a bar the reader drags to grow it up |
|   5 | `goal`              | What do you want from walking?           | Question, several answers                                                          |
|   6 | `activity`          | How active are your days?                | Question                                                                           |
|   7 | `obstacles`         | What gets in the way of walking more?    | Question, several answers                                                          |
|   8 | `how_it_helps`      | Here's how {name} helps                  | A card per obstacle, each something the app really does                            |
|   9 | `other_apps`        | Have you tried other step or habit apps? | Question                                                                           |
|  10 | `other_apps_reason` | What made you stop?                      | Question, several answers, after a yes only                                        |
|  11 | `different`         | Pixfin works differently                 | Most step apps against Pixfin, led by the reader's reasons                         |
|  12 | `source`            | Where did you hear about Pixfin?         | Question                                                                           |
|  13 | `placement`         | Where should {name} live?                | Question, several answers                                                          |
|  14 | `health_kit`        | Let {name} see your steps                | Permission: Apple's Health sheet                                                   |
|  15 | `walk_time`         | When can you usually walk?               | Question, and a time                                                               |
|  16 | `reminders`         | {name} will remind you at 12:30          | Permission: notifications, after a time only                                       |
|  17 | `building`          | Building {name}'s plan                   | Loader, while the week's read really runs                                          |
|  18 | `plan`              | Your plan: 4,800 steps a day             | The plan, where it goes, what it buys {name}, the answers it came from             |
|  19 | `rating`            | Pixfin is made for walkers like you      | {name} grown up; Apple's rating dialog a second after it arrives                   |
|  20 | `commit`            | Ready to walk with {name}?               | {name}'s empty tank, held down to fill; Let's go opens the paywall on it           |

**Page one** is Brainrot's first page with Pixfin's screens in the phone: an iPhone drawn in code (SharedUI's `PhoneMockup`, the widget how-to's) on a wheel whose hub is far below it, turning every 2.5 s, always forward, through the tank, the Progress tab scrolled to the plan and the Gallery with every species collected, every figure the app's own arithmetic on one example reader's steps and the creatures they raised, five weeks into a plan and dated from today (`OnboardingConceptSample`). The tank is live: the betta swims a stage short of grown in its drifting water (the tank's own `TankBackgroundView` and `CreatureShowcaseView`), under the tank's chrome drawn to its measurements - the pills with the sound on, the morph button, the steps panel and the tab bar, in glass drawn rather than real, since real Liquid Glass stays upright and swelled to the tilted phone's bounds on every turn. The Gallery's bubbles rise through its water as the app's do, and the Progress tab is a still. Water above, a ground below for the words, whose label and headline crossfade in place as each slide arrives, with no haptic. It turns by itself only in the foreground with VoiceOver off; under VoiceOver the words are one adjustable element, under Reduce Motion the phone stays upright and its screen crossfades, and at accessibility text sizes the words stand alone.

**On an iPad the phone is an iPad** (SharedUI's `PadMockup`, drawn off the Simulator's iPad Pro 13-inch), turning through the same example reader's three screens laid out as the app lays them out on an iPad: the tank under a tab bar across the top, the Progress tab at its top with Goals met over the plan in the tab's capped column, and the Gallery at its top, its header over every biome, a row each. Its status bar is an iPad's: 9:41 in the reader's own clock, today's date as SpringBoard writes it in their language, and Pixfin (`PadStatusBarMockup`). Which device the page draws is one switch (`MockupDevice`), and where each screen's chrome sits on it one value (`OnboardingConceptChrome`), whose layout the screens follow rather than the device, so the iPhone Duo will be a case of its own with its measurements, each of its screens in whichever of the app's two layouts it takes there.

**Page two's words type in**, as Brainrot's second page's do, measured off its recording: once the push has landed the title appears a letter every 60 ms, then after a 0.6 s beat the line under it at 50 ms a letter, each letter whole in the place it will finish, so nothing moves as they fill, and each with a heavy tap (a space taps nothing). The carousel under them holds still until a second after the last letter lands, then starts to drift; everywhere else it holds 4 s first. Only on the way forward: a return to the page, Reduce Motion and VoiceOver get the words whole, and VoiceOver reads them whole throughout (`OnboardingTypewriter`).

**Page three's field opens empty**, with the companion's suggested name greyed out in it (§3.12), and Continue waits for a name typed, as the question pages wait for an answer. **Its companion is out of its tank**: the adult the carousel drew, at the size it drew it, floating in its own water on the tank's swim and answering a tap and a double tap as the tank's creature does, counted as the meet and rating pages' touches are. It shrinks as the keyboard rises, and gives its room up where too little is left.

**On an iPad the Health page says where the steps come from**, under its line and before the request: an iPad has no step counter, so the reader needs an iPhone or Apple Watch on the same Apple Account, which the Health app syncs to the iPad (`Onboarding.HealthKit.Pad`). The plan page's no-steps ask says the same after it.

**The meet page's bar** is a first tank's own steps bar under the reader's companion: dragging it grows the companion a stage at a time, each stage-up waiting for the last as on the tank (§3.7.2), a drag back swaps the earlier stage in at once, and nothing is kept.

**The plan page's *"8,000 steps a day by …"* and its *How we set it* are the Progress tab's too**: one sentence and one disclosure in `SharedUI` (`WalkPlanWords`), which the tab's Your plan card (§3.19) says every day after, counted from the day it is read.

**A plan already at 8,000 a day or past it is not drawn as a line.** Its line had nowhere to rise and ran flat over the target's dashed rule, its own number top left and 8,000 bottom right, which reads left to right as a fall to 8,000. Its card is *"Already past the target"* (*"at"* for exactly 8,000) over a scale from nothing, *"Your plan: 11,100"* pointed at past *"Target: 8,000"* (`WalkPlanTargetScale`), under *"Your plan is already above 8,000 steps a day. Walk it to stay there."* A rising line names its numbers too (*"Start: 4,800"*, *"Target: 8,000"*).

**The plan page's line draws itself in**, the reference app's weight chart measured off its recording: once the push has landed and the chart is half on screen, the start pops in with its label, the line climbs to 8,000 in 1.5 s with its fill behind it, the end pops and sends out a ring as the line arrives, and *"8,000 steps a day by …"* fades in under it a line at a time. The finished chart is the one the page always drew; the reference's trophy at the end is the ring, which does not stay. Only on the way forward: a return to the page and Reduce Motion get it drawn, and the scale is simply there (`OnboardingPlanDrawing`).

**The commit page's tank fills while its button is held**, in two seconds, and drains twice as fast when it is let go. The phone ticks under the finger the whole way, with the heavy tap the tour's other taps use: once as it lands, then at every twentieth of the tank the water passes, each tick firmer than the last, until the full tank plays its payoff; draining and the default action's half-second rise are silent. The companion shows wherever the water has reached, cut off at the surface, so it rises into view with the water from its lowest part up; it used to wait for the middle of the tank and fade in, which put everything below the surface on screen at once.

**The shell** moves one page at a time and only on a control: a push between pages (a cross-fade under Reduce Motion), a progress bar and a back arrow along the top (on every page but `concept`, the loader, the plan, `rating` and `commit`), and the page's one primary control pinned below its content; page one's Get started and the Continue on pages two and three play the tank's completion haptic, iOS's success pattern over a heavy tap, as they are pressed. There is no swipe: the paged `TabView` before it let a swipe cross the Health page without presenting Apple's sheet. The bar fills by the reader's own path, whose conditional pages join just ahead of the reader, so it never jumps backwards. On the seven question pages the band ends in the companion's hero disc, which hops at every answer that changes; the band keeps the disc's room wherever it draws the bar, so the bar is one length throughout. One backdrop runs under every page: Still Water until a companion is chosen, since a new reader has picked no biome, then the journey that creature's carousel tank was drawn in, which is also the tank the purchase starts. On page two it changes with each tank tapped, cross-fading, and page one shows the same water if the reader goes back to it.

**Two shorter paths.** A returning subscriber gets out in three taps: `concept` carries *"Already subscribed? Restore"*, or *"Welcome back. Skip ahead"* once the launch reconcile has said premium, and either leads to `health_kit` (skipped too when steps are readable) and ends the tour with no questions, no companion, no plan and no paywall. **Settings → Replay onboarding tour** (§3.17) runs `concept`, `health_kit` and `plan`, with a close button: it reaches Apple's Health sheet for somebody who never saw it (§3.3) and re-reads the plan, asks nothing, never writes the answers, and names the running tank's creature.

**Rules that must survive.**

- **Every answer comes back.** If nothing later - a page, the plan, the reminders or the paywall - uses an answer, the question does not ship. The one exception is `source`, which feeds attribution rather than the reader and costs one tap: with no IDFA, no attribution SDK and person profiles off (Stack §11), nothing else can say which channel brought a paying reader.
- **A permission page ends in Continue, and Continue presents the system prompt.** No Yes/No, Skip or Not now stands in front of a system prompt: an in-app skip before the sheet is what App Store Guideline 5.1.1(iv) forbids, and this tour has been rejected under it before. A Not now appears only once the system has answered - Health's blocked state, the plan's no-steps ask, the reminders page's declined state - and it keeps the tour from ever becoming a lock. Health never says whether read access was granted, only whether steps come back, so a wall would trap iPads, phones with no step data, and App Review, whose managed devices fail the Health request (none of 23 review passes on record had readable steps). **Do not remove it.**
- **Every way off a page leads forward, and nothing is a lock.** A failed request, a denial, a missing answer and a restore all continue the tour or finish it; a sheet that never presented once stranded App Review. A hold, a drag or a dialog always has another way through, so VoiceOver, Switch Control, Voice Control and a keyboard can do all a finger can: the hold button's default action fills the tank at once.
- **HealthKit numbers, and answers about the reader's body, stay on the device.** The plan's numbers are read, shown and dropped - never stored and never sent, not even bucketed. The day the plan started is stored (`@Shared(.planStartedOn)`), never its number: that day's goal is worked out again from Health whenever it is asked. The goal and activity answers never ride an event, nor does the companion's name, the reader's own text. The table below says what does leave.
- **The companion's name has no grammatical gender.** A sentence that interpolates it must not end on an adjective or participle that would agree with it, the rule Stack §3.3 applies to creature names in Italian and French: *"{name} grows up"* is safe in every language, *"{name} is ready"* is not. The reader's gender is unknown too, so an adjective describing the reader (*ready*, *made for walkers*) takes a construction that agrees with no one. Every string that says the name has a no-name variant, because a missing answer is normal: the returning subscriber and the replay ask nothing.
- **Apple's rating dialog only, asked when a page arrives, never from a control.** `rating` asks through `AppStore.requestReview(in:)` a second after it arrives, the only prompt App Store Guideline 5.6.1 allows, and works whether or not the system shows it: its Continue never waits, and no copy asks for a star. Apple's design guidelines advise against asking this early; with no ratings on the listing (none in the US, GB or DE on 2026-09-26) the tour asks anyway, knowing a reader who rates and then meets a paywall with no ✕ may come back with one star.
- **The paywall holds until StoreKit answers** (*The completion gate*, below).
- **Only honest numbers and honest proof.** Every number on a page is arithmetic the app really does - §3.7.3's goal, `StepPace`'s days, the plan rising about 500 a week - with no invented social proof (the reference's *"Join over 10 million people"*), no loader line for work that is not happening, and no discount (§4). No page and no paywall shows a star average, a ratings, user or subscriber count, or a logo: none would be true, and a number bundled at release goes stale. The one proof allowed is a real App Store review quoted verbatim, once there are some to quote.
- **New metrics never add a page.** Sleep (v1.1) and mindful minutes (v1.2) ask for their permission inside the app, where each feature first appears.
- **Carried over from the old tour.** Walk reminders need no Health permission. Every string, the `NS*UsageDescription` ones included, is localized in all nine languages from the start (the steps-garden precedent's English UI shows a Japanese Health prompt), and Apple's Health sheet gives the page's own reason, the plan and then the creature. No ATT. Every forward control is the accent-tinted glass capsule (Stack §3.0) but one, `commit`'s hold button, a tinted glass circle because it is held rather than tapped, and none carries the attention pulse: a run of screens each ringing its one button is a drumbeat, not a cue, and the hold button's filling ring is progress rather than a cue. **Open Health is tinted, on evidence**: of the first 60 real readers to finish the old tour, 22 had no readable steps and 5 of them ever fixed it.

**Where the answers go.** `OnboardingProfile` in `Models`, persisted as `@Shared(.onboardingProfile)`: an App Group file never mirrored to CloudKit, since it records one install's run through the tour rather than progress. Each page writes its own field when its Continue is tapped, `nil` means not asked, and the replay reads it without writing. Nothing HealthKit-derived is in it. The last column is the analytics rule: an answer rides an event only where it says so.

| Field                | Page                | Read by                                                            | Leaves the device                   |
| -------------------- | ------------------- | ------------------------------------------------------------------ | ----------------------------------- |
| `companionSpeciesID` | `companion`         | every later page; the paywall; the tank the purchase starts        | Yes, as `chosen_species_id`         |
| `companionJourneyID` | `companion`         | the backdrop; the tank the purchase starts                         | Yes, as that tank's `journey_id`    |
| `companionName`      | `naming`            | every later page; the paywall; that tank; the trial and walk reminders | Never: the reader's own text        |
| `goals`              | `goal`              | `plan`                                                             | Never: a weight goal is health data |
| `activity`           | `activity`          | `plan`; the tank's starting goal (§3.7.3)                          | Never: fitness data                 |
| `obstacles`          | `obstacles`         | `how_it_helps`                                                     | Yes                                 |
| `triedOtherApps`     | `other_apps`        | `other_apps_reason`; `different`                                   | Yes                                 |
| `otherAppsReasons`   | `other_apps_reason` | `different`, only while the yes stands                             | Yes                                 |
| `source`             | `source`            | `onboarding_completed` and every `paywall_*` event                 | Yes, as `acquisition_source`        |
| `placements`         | `placement`         | the widget how-to once the purchased tank first shows (§3.17)      | Yes                                 |
| `walkTime`           | `walk_time`         | `reminders`; `building`; `plan`; the trial reminder's hour (§3.16) | The option only, never the time     |

**The completion gate.** Finishing the tour on a fresh install hands over to the hard paywall (§3.16), whatever the permissions: a full-screen cover with no ✕ that only a purchase, a restore or a redeemed code takes down. The paywall the tour opens starts on the reader's walk, their week beside their plan, with the tour's companion, and a purchase starts that companion's tank under its name. A reader StoreKit already counts as premium passes the gate and is owed the same hand-off, paid once the launch CloudKit restore has answered, so a returning subscriber's own tank, days active and tank count come back first and a running tank is never replaced (a restore still unanswered after six seconds lets the hand-off go, and they choose on the theme step). `hasSeenOnboarding` keeps the tour off every later launch, and the Settings replay never opens the paywall.

- **The gate is decided on StoreKit's answer, never on the entitlement slice's default.** A reinstall starts with nothing on disk, so a subscriber's `iapEntitlements` reads `.notSubscribed` until the launch reconcile has answered (`entitlementResolved`). Up to 2.2.0 the gate was decided against that default, and a subscriber who reinstalled met the paywall straight after the tour.
- **The reconcile starts at process launch, onboarding included** (`RootFeature.launch`). If it has not answered when the tour ends, the gate is **held**, never dropped, and keeps the first reason that reached it, so a held `onboarding_completed` is not relabelled `launch_gate`. In Release it commits "not subscribed" only after re-reading for about 12 seconds, since StoreKit gives no signal that a fresh install's purchases have synced; a tour of several minutes nearly always outlasts that. Nothing is locked in that window either: the theme step's Continue is what keeps it from starting a tank (§3.0). Shutting the gate on the unconfirmed default and reopening it once StoreKit said premium would still be the paywall a subscriber saw.

**Analytics.** `onboarding_step_viewed { step, direction }` on every arrival, and `is_replay` on every event. A question page's Continue fires `onboarding_question_answered { question, answer, answer_count }`: `answer` (the chosen option ids, several joined by `,` in the page's order) only where the table lets the answers leave, and `answer_count` only on a page taking several. Picture and payoff pages keep `onboarding_next_tapped { step }`, page one's with `slides_seen` (how many of its three slides had been on screen, 1 to 3: whether anybody watches the phone turn), and the permission pages have their own (`onboarding_health_kit_*`, `onboarding_reminders_*`). `meet` reports `onboarding_growth_dragged { species_id }` on a visit's first drag of its bar and `onboarding_creature_grown { step: meet }` when the companion takes its last stage there (rows with `step: concept`, and its tap events, are page one's old growing betta), `rating` reports `onboarding_review_requested` once Apple's dialog has been asked for (never whether it showed), and `commit` reports `onboarding_commit_started` on the first press of its hold button and `onboarding_commit_completed { attempts }` when the tank is full (the presses it took, 0 through the button's default action; many starts and few completions would mean the hold is too long). `onboarding_completed` carries `health_kit_granted`, `reminders_granted` where this run reached the reminders page, and `acquisition_source` wherever the source page was answered. **How to read it:** arrivals per page against `concept`'s arrivals is the drop-off curve, and trial starts per install (`paywall_purchase_succeeded`) is the only number that says whether the tour works. Completion was 34 of 35 on the old tour and will fall; that is the expected price, worth paying only if trial starts per install rise. At about 25 readers a week nothing can be A/B tested, so compare releases, and cut any page where the curve falls off a cliff.

**Up to 2.3.0** the tour was five pages in a paged `TabView`: `concept`, `surface` (the widget and the watch), `depth` (four creatures nobody could choose), `health_kit` and `notifications`, which asked for the tank-completion push and went with it (§3.6). Rows from those releases name those steps, and from 2.2.0 carry `via` (`control` or `swipe`). The six `onboarding_notifications_*` ids and `notifications_granted` are retired and never reused.

### 3.11 — Accessibility baseline
- **Source:** WA "with declining eyesight I'd love for the numbers to be darker" (5★ user)
- Dynamic Type support
- **VoiceOver** — every screen reads correctly: decorative art `.accessibilityHidden`, all controls labeled (including transient loading states), screen titles exposed as headings, and focus follows in-place navigation. Tank state is surfaced through the SwiftUI chrome layered over the VoiceOver-opaque SpriteKit scene ("Tank 60% complete, 3 rare fish present"). Authoring conventions in Conventions §6.9.
- High-contrast mode

### 3.12 — Creature naming
- **Source:** WA "wish I could name my fish" (star patty + multiple others); SG: 1 reviewer wanted customization. **[Strong]** evidence — promoted from v2 backlog.
- **One creature per tank** (per §3.7.1) means naming is the central, default behavior - every tank prompts the user to name their creature on creation, and the name follows the creature into the gallery on completion. Naming is no longer a discoverable advanced feature; it's a baseline expectation. **One tank skips the prompt**: the one a purchase on the paywall starts, which opens already running under the name the onboarding tour gave it, or under its species' suggested name when the creature was chosen on the paywall itself, and is renamed from the name button like any other (§3.16).
- **Single tap** on the creature → in-place reaction animation (see §3.2) — small delight, no UI takeover
- **The creature's name on the tank's top row** (§3.15) → opens the detail sheet: editable name, species, per-tank stats, and "did you know?" facts (links to §3.14 educational layer). The detail sheet is the principal way users browse encyclopedia content for the species in their current tank.
- **Long-press** on the creature → opens the same sheet. Kept as a second door: a user already looking at the creature is in the right frame of mind, and taking the gesture away to make a point about discovery would trade one entry point for another rather than add one. **The two are told apart by their own analytics ids** - `tank_creature_name_tapped` and `tank_creature_long_pressed`, split per surface the way the share action already is - because the question the name button was built to answer is *how many visits does the labelled door produce that the gesture never did*, which one merged count cannot report.
- **The name button exists because the gesture was, in practice, undiscoverable.** Over 90 days the long-press fired **8 times from 4 people, every one of them a developer device** - literally zero real users. It is not that the creature is hard to find: in the same window **9 real users across 9 cities tapped it ~70 times between them**, against 37 people who ever opened a tank. Every user who reached for the creature reached with a tap, got the §3.2 reaction animation, and never learned there was a sheet behind it. A long-press has no affordance; a name does, and it is the right one - a proper noun the user typed, sitting directly above the animal, opening the sheet where that name is edited. Same failure and same fix as the reminders bell and the Encyclopedia's "Browse all species" row, both of which were promoted to a visible top-level surface when their analytics read zero.
- **It is also the only route VoiceOver has.** The SpriteKit scene is exposed as a single `.isImage` element with no custom action (Stack §3.1), so until the name became a button the detail sheet was unreachable with VoiceOver on. Its label is the name and its hint says what it does.
- **A sixth quick-stat pill was the other candidate and was rejected twice over.** It points away from where the intent demonstrably is - those 70 taps landed on the creature, not in the top-right corner - and there is no honest icon for "your creature" that isn't just the creature. It also doesn't fit: see §3.15's arithmetic, where a sixth circle costs 48 of the 77 points of slack a name has beside the five-pill row. (A sixth pill has since shipped - the Premium crown - and that is exactly what it costs; §3.15 has why it is payable there and would not have been here.)
- **If the labelled door still reads near zero, the next lever is the gesture itself** - move the sheet onto the single tap and push the §3.2 reaction to the double-tap, which the scene's recognizers already support. Held in reserve rather than shipped first because it costs two real things: the instant tap reaction is a validated WA praise theme, and making the single tap wait on the double-tap recognizer puts ~300 ms of dead time before the sheet presents. Pay that only if the free fix fails.
- **Naming is free** - pet-style attachment is a baseline expectation, not a premium gate. **Both naming fields open empty, with a suggested pet name greyed out as the placeholder**, and the user types the name: *"Pip"* for a guppy, *"Spud"* for a sea pig, *"Pudding"* for a blobfish (`Species.<id>.SuggestedName`, one per species in SharedUI's catalog). They used to open filled in with the species' name, which made *"Guppy"* the name of every creature nobody renamed. A tank nobody named - the paywall-chosen one - starts under the suggestion (`Species.defaultCompanionName`), so it is a name too.
  - **A suggestion is a name, never the animal's word for itself, and it is adapted per language rather than translated** - *"Nugget"* for a goldfish is *"Pépite"* in French and 元宝 in Chinese. `SpeciesSuggestedNameTests` holds every language to a suggestion that differs from all of its species names and all of its other suggestions. Avoid famous characters (Nemo, Dory) and a species' morph names.
  - **Analytics never sends the name**, only whether it is the suggestion typed out: `used_suggestion` on `onboarding_companion_named` and `theme_picker_confirmed`, which says whether the suggestions are names people keep. It replaced `renamed`, retired with the prefill.
- **Names are capped at 32 characters**, enforced at both entry points (the naming step and the rename field). The bound was decided from below while the field was *prefilled* with the species' localized display name, the longest of which across the nine locales is 25 characters (German *"Pfauen-Fangschreckenkrebs"*), and tanks named then keep those names. 32 clears it while staying short enough that the tight canvases - the tank's top row, the widget, the watch complication - show a real name rather than an ellipsis. **Characters, not bytes**: an emoji or a flag costs one, matching what the user sees. Enforced in the two reducers rather than on the text fields, so a *paste* is bounded too. **The over-long value is let into state and shortened one turn later, never clamped inline** - clamping inline runs re-entrantly inside the `TextField`'s own setter, mutating the value underneath a field that has not finished committing its text and will overwrite it on return, and the net state change is 32 -> 33 -> 32 within one transaction so nothing re-renders to correct it either. That combination shipped once and looked exactly like it sounds: a counter reading 32/32 above a field holding forty-odd characters. Because the shortening lands a turn later, both commit paths clamp again defensively - a paste followed straight away by Confirm can outrun it. Never at persistence, though: a tank saved before the cap shipped keeps the name it has, because silently shortening a name the user chose is the same quiet revision the name-freezing rule below exists to prevent.
- **Both fields show a "12/32" counter**, always, not once the user nears the limit. The cap is enforced by clamping the binding, so typing past it is a no-op - correct, and on its own indistinguishable from a stuck keyboard, which is what the counter exists to explain. A counter that appears only in trouble arrives after the moment it was meant to explain. It emphasizes at the limit through weight rather than turning red: reaching the cap is not an error, and the app never tells the user off (the same rule that phrases the daily water cap as an achievement). One `SharedUI` component serves both fields; VoiceOver reads it as words ("32 of 32 characters"), since a screen reader renders the visible ratio as a date or a fraction.
- **Both fields wrap rather than scroll.** A single-line `TextField` shows a long name as *"Goldfishyyyyyy…"* and hides the rest behind a cursor the user has to drag - unacceptable on a sheet whose entire subject is the name they chose. Both are vertical-axis fields limited to three lines, so the whole name is on screen at any length the cap allows. Two things follow. A vertical field's **return key inserts a newline instead of submitting**, so newlines are stripped alongside the length clamp - a name travels to the tank's top row, the widget, the watch complication and both share cards, every one of which draws it on one line and would drop everything after an embedded break. They are *removed* rather than replaced with a space, so Return reads as a visible no-op. And the return key is relabelled **Done** and made to dismiss the keyboard, which takes two halves that only work together: `submitLabel(.done)` relabels it, and a `dismissesOnReturn` modifier watches for the newline it inserts and resigns focus. The newline *is* the signal - the value still carries it when the view sees it, because the reducer strips it one turn later on purpose. Neither half stands alone: the label without the modifier is a lie (nothing happens), and the modifier without the label is a Done button wearing an arrow. Neither field ever had an `onSubmit` behind that label, and a vertical-axis field would not call one anyway. The detail sheet additionally dismisses its keyboard by dragging (`scrollDismissesKeyboard(.interactively)`), and by the X, which commits.
- **Rename window: active tank only.** The user can rename the active creature any time during its tank's life — the detail sheet's `TextField` writes through to `currentTank.companionName`. This is also the regret-fix path §3.7.1 leans on (mid-tank abandonment is forbidden; rename reframes the relationship instead).
- Names + species persist into the gallery — a completed tank's creature is permanently part of the user's named-creature roster.
- **Gallery records are name-frozen at archive.** Once a tank is archived to the gallery, the creature's name is part of the historical record and cannot be edited. The gallery is a photo-album-style artifact ("this is what you called Goldie at the time"), not a live mutation surface - consistent with the broader *progress is permanent* rule (no destructive controls anywhere; no soft revisionism either). Typo-at-creation mitigation lives in the creation form (auto-trim, auto-capitalised words, the character counter) plus the active-tank-life rename window above.
- **Personality archetypes are explicitly out of scope for v1.0** — the original spec proposed subscriber-only behavioral flavors (*Curious / Calm / Bold / Shy / Drifting*), but the system is dropped to keep the v1.0 surface tight. Naming alone carries the "pet-like attachment" loop. May return as a v2 backlog item if review evidence demands it.

### 3.13 — Tank decor *(deferred — not in v1.0)*

- **Source:** WA "wish I could buy decorations" (allthecoolnicknameweretaken172), "little store from points earned" (Redvelvcake), detailed customization request (me-,-). **[Strong]** evidence.
- **Cut from v1.0.** Decor was specced as a v1 feature but pulled to keep the launch surface tight: the home tank scene is small and creature-dominated, so per-item drag-to-place decor has little room to read well at that size. The feature is parked for a post-v1 release (see §6 backlog). v1.0 tanks render the theme backdrop + journey scenery + the central creature only — **no decor catalog, no decor UI, no starter decor**.
- **Schema retained for a clean return.** So re-adding decor later needs no persistence/CloudKit migration, the storage slot ships now and stays empty: `Tank.decorPlacements` and `GalleryRecord.decorPlacements` remain `[DecorPlacement]` (always `[]` in v1.0), and the `DecorPlacement` model (`id` + `decorItemID` + normalized `x`/`y`, 0…1 top-left origin) ships with the data layer. There is no `DecorStoreFeature` target in v1.0.

**Design preserved for when it returns** (condensed from the original spec — re-derive specifics fresh against the then-current art + scene size):

- In-tank **static** cosmetics (rocks, plants, sand colors, anemones, kelp, geodes, shipwrecks, background variants) — everything visual besides the central creature; no growth states.
- **Decor-vs-live disambiguation:** some species (anemones, jellyfish) could appear both as ambient static decor and as a tank's live, named central creature — visually distinct, non-conflicting layers.
- **Hybrid catalog:** universal items (any theme) + themed items; a "Shared" tab plus a tab per unlocked theme.
- **Two acquisition paths** (not separate IAPs): ~50% earned via gameplay milestones (free), ~50% gated behind an active subscription.
- **Per-account-forever unlocks; soft-revoke on lapse** — a lapsed subscriber can't place *new* premium items, but already-placed items in the active tank and in archived gallery tanks are never rug-pulled (§5 principle 1).
- **Placement Model C:** 2–3 theme-default starter items at tank creation + mid-tank drag-to-place / remove / rearrange against the live scene; per-tank state in `currentTank.decorPlacements`, archived with the gallery record (feeding the optional "re-render this tank" path in §3.9) but never shown in the gallery cell.

### 3.14 — Educational layer
- **Source:** SG 3★ critique (2bmm0): "tulips sprout from dicotyledons, 3 tulips bloom from one branch — doesn't match real plants, feels off." **[Strong]** evidence — promoted from v2 backlog.
- Real, biologically/botanically accurate species — not procedurally generated. Each fish and plant in Pixfin maps to a real-world species.
- **"Did you know?" facts** surface via long-press on a fish or via the species detail screen
- Content covers: fish behavior, habitat, feeding, conservation status; plants cover native habitat, growth pattern, real-world ecology
- **Encyclopedia view** groups species by theme — five sections: Freshwater, Tropical Reef, Deep Sea, Satoyama, Amazon
- **Every section reads for anyone who can open the Encyclopedia.** A free user used to see only Freshwater, with a "Subscribe to explore" cell in place of each paid biome's species; those cells and their copy went with the other locks in 3.0.0 (§3.16).
- **Marketing content stays sharable on free tier.** "Did you know clownfish change sex?" is a Tropical Reef fact, but a free user encountering that fact via a TikTok still gets the species detail screen from the link — the gating only applies to *browsing* the full premium-tier encyclopedia, not to inbound deep links from marketing.
- **The species detail is also the Gallery's un-raised destination** (§3.9), so it carries two things the Encyclopedia alone wouldn't need. A **collection strip** above the hero says where the species sits in the user's own roster — *"Raised 3 times"*, or *"Not yet raised · 5 growth stages"*, the stage count being the concrete thing an un-raised species has to offer. And a primary **"Raise this one next"** CTA switches to the Home tab and opens the new-tank flow with that species' theme preselected and the species itself already selected at the species step. **The strip sits above the hero; the CTA is a navigation-bar item**, labelled with a short verb (*"Raise"*, de *"Großziehen"*) and carrying the full sentence as its accessibility label. It has no good home inside the entry: a filled capsule above the hero reads as a promo banner butted against a full-bleed photo, and an entry runs to a hero, a quick-facts row, the fact bullets, three prose sections and a life-stage list, so a button after all of that is one nobody scrolls to. A bar item is neither - it costs the entry no vertical space and stays on screen the whole way down. The cost is that the bar becomes a fixed canvas holding that label, the back chevron and a centre-aligned species name, so a long pair (German *"Großziehen"* beside *"Schneeflocken-Muräne"*) is what would truncate the title - worth checking in the long locales, since no snapshot suite renders a navigation bar.
  - Both are read **live** off the active tank and the archived roster rather than captured when the screen is pushed. A tank can complete while this screen is open and the Home tab is not - a HealthKit background step delivery filling the steps bar - so a captured flag would leave the CTA wrong in both directions until the user backed out and returned.
  - While a tank is running the bar button is **removed** rather than disabled, and a calm line under the strip names the rule instead (*"You're raising a creature right now. Finish that tank and this one can be next."*) - mid-tank abandonment is forbidden (§3.7.1), and a greyed-out button reads as a bug the user caused. The guard is enforced in the reducer too, because the tank can be seated between render and tap.
- **Every colour morph has an entry of its own**, pushed from a row in the species entry's Varieties list (and from the same list on an archived creature's entry). It exists because the content already did and had nowhere to be read: each of the fifteen morphs carries a provenance line, two paragraphs of prose and three facts, and before this screen the prose rendered on exactly *one* surface - a creature you already owned that was wearing it - while the facts rendered there and on the offer sheet. So a morph's reference content lived on the sale screen, which is the inverse of the rule the Varieties list states about itself: *where a morph is bought is the offer sheet; this is where you read about one.*
  - **What is on it:** the morph's photograph, the species name as an eyebrow over the variety's own name and the scientific name, the provenance line, the prose, and the three facts. It closes on a line saying why the entry is shorter than a species entry - a variety differs only in colour and pattern, so size, habitat and behaviour are the species'.
  - **Everything species-level is deliberately absent**, and that includes the life stages. Repeating the habitat, diet, behaviour, size, lifespan, range and conservation status would be the species entry with a different title, and that entry is one back-tap away. A **"How it develops" strip - the morph drawn at each of its species' growth stages - was built and then cut for the same reason**: the species entry already lists the ladder, and a second list of the same five stages one level down reads as a repeat rather than as new content. What it uniquely carried was the *art*, showing the morph arrive rather than switch on (§3.7.1) - real, and not worth five rows of vertical space on a page whose subject is a colour. If it ever returns it should return as something the species entry cannot be mistaken for: a horizontal strip, or a scrubber on the hero.
  - **Every morph has its photograph, and the entry copes without one.** A morph photo is `<species>-<variant>-photo` and is resolved exactly like the species' own; without one the hero falls back to **the morph's own terminal-stage sprite** rather than to the species photograph. That fallback direction is the point: a sprite is guaranteed present (the whole morph is gated on its art) and is unambiguously this variety, where an orange common goldfish under the word "Black Moor" contradicts the page it is heading. Note this is the opposite of the sprite rule, where a missing variant *does* fall back to the canonical art - a half-delivered morph should still look like the animal.
  - **The row's disc draws the morph's *hero* art, not its terminal-stage sprite.** Same shape argument the tank's morph button is under (§3.7.1): a fish in profile is roughly 3:1, so fitting one into a circle leaves a thin band of colour and a lot of empty disc, and colour is the row's entire subject. The hero is the simplified near-square card art drawn to read at exactly this size. **The rule is about the container, not the surface** - a small circle takes the hero, a large hero band takes the detailed stage sprite (which is what the offer sheet's own hero card and this entry's photo placeholder do). Three circles draw stage sprites instead. Two predate the rule: the offer sheet's 56pt selector strip and the species roster's 36pt row disc. The third breaks it by product call: the paywall buttons' 34pt chosen-creature disc (§3.16), which has to show the creature the reader tapped as the carousel drew it.
  - **The row that opens it carries a chevron, and only where it opens something.** `SpeciesInfoSections` is drawn by three screens; the two on the Gallery tab's navigation stack push the entry, and the tank's creature-detail sheet leaves the rows as plain reference lines - there the tank's own morph button is the way to change colours, and a page offering to do it again from inside a modal is a second door to the same room. The disclosure indicator tracks that exactly: an unlabelled control is one nobody uses, and a row advertising a destination it does not have is worse.
- **The entry offers to put the variety on the creature you have.** A **"Use"** navigation-bar item - short label, full sentence as its accessibility label, on the same pattern as the species entry's "Raise" - switches to the Home tab and opens the colour-morph sheet (§3.7.1) on that variety. Applying it is one tap, since every morph is free to anyone who can open the app, and the sheet dismisses onto the tank with the creature already wearing it.
  - **It is offered in exactly one of four states, and the other three each get a sentence instead of a greyed-out button.** The tank is running, is of this species and is not already wearing this variety → the CTA. Already wearing it → *"Your creature is wearing this variety right now."* A tank of another species → mid-tank abandonment is forbidden, so it says so. No tank, or a finished one (which freezes its morph at archival) → *"Start a tank with this species and you can raise this variety."* The state is read **live** off the active tank rather than captured at push time, for the reason the species entry reads it live, and the rule is re-checked in the reducer *and* again on the Tank side: a wrist log or a background step delivery can finish the tank between the render and the tap, and the trip through two reducers is another window again. A refusal is silent - the user lands on the Tank tab, which is the honest answer.
  - **The sheet is built exactly as the tank's own morph button builds it, and only then is the selection moved.** Its `selecting:` argument does not mean "show me this one" - it means the morph the creature is *already wearing*, and passing the requested variety there would tell the sheet the fish is wearing something it is not. **It used to decide whether the strip carried the way back to the species' own colouring as well, and no longer does.** While a morph cost money the way back appeared only on a tank that had worn or bought one, so the mix-up was visible: a tank that had never owned a morph was handed a revert entry with nothing to revert to. The way back is now derived from the entry point and leads the strip over any running tank (§3.7.1), so the two orderings build the same sheet, and what this one keeps is an argument that tells the truth about the fish.
  - **This is a third `morph_entry_point`, not the tank's.** The whole argument for having the value at all is that surfaces convert differently, and "does reading about a variety sell one" is precisely the question a count merged with the tank button's cannot answer. It also gave the mid-tank apply its own bug to fix: that event hardcoded `tank`, and now reads the entry point off the sheet.
- Quality leap over the steps-garden precedent's procedural-AI plant generation; turns "feels off" into "feels carefully made"

### 3.15 — Top-bar quick-stat pills
- **Source:** the steps-garden precedent's home-screen pattern - small pill-shaped counters in the top-right of the home screen. Quick-glance numbers without taking layout space.
- **Active-tank home screen - three pills**: **Reminders · Sound · Share**. The Stats pill between Reminders and Sound went in 3.0.0, when its screen became the Progress tab (§3.0, §3.19). There was also a trailing **Premium** crown for anyone without a subscription; it is **retired with the hard paywall** (§3.16), which removed every paywall entry point inside the app. The *The Premium pill* subsection below is kept as the record of what it was and why it sat where it did - read it as history, not as a description of the shipped row. (The original three-pill design's "Creatures raised" and "Decor items unlocked" pills are both dropped - see below and §3.13.) The row **shares its line with the creature's name (§3.12)**, and the day-counter caption (§3.7) takes the full width of the line beneath:

  ```
  Goldie                    [pills]
  Day 3 · Sub-adult
  ```

  **The layout steps down through two arrangements, and the PILLS are what force the step: the single row survives only while the block fits inside half the row.**

  ```
  A   Guppy ›                        [R][*][^]      one pill row
      Day 3 · Sub-adult

  B   Clownfish ›                       [R][*]      two-row pill grid (large type)
      Day 3 · Sub-adult                    [^]
  ```

  **What the half resolves to.** The three pills are 148 pt, 134 with no reminder switched on (the Reminders pill then carries no count and is a 38 pt circle, below), against a half-row of 168 pt on a 375 pt phone and 200 pt on the widest at 440. **So every phone is A at the default type size, and B is what large Dynamic Type steps down to.** It was the other way round while the row carried the Stats pill: four pills were 196 pt and five with the crown 244, and B was the rule on phones. The completed screen's two circles are 86 pt, inside half of even the narrowest row, so that screen keeps its single row everywhere. Neither is special-cased - both fall out of the same comparison, which is why the rule is stated over widths rather than as a size-class check that would have had to carve the completed screen back out.

  **Why half, rather than "as much as the name can live with", which is what it used to be.** A survived while the creature's name still fit beside the fixed block, which left it 67 pt on a 375 pt phone and 29 with the crown. A name at the pills' own size, on the pills' own baseline, in a sliver of width reads as a label on a toolbar rather than as the screen's title - and the day line beneath it is then an orphan, a full-width grey line with the right half of its row empty. B fixes both at once: the name takes its own line with the day counter under it, which is a title over a subtitle, and the pills become a block in the corner instead of a band running most of the way across the top of the water. A band is the worse shape over a scene, and it is the arrangement where the name stops looking tappable - which is the entire reason it became a button (§3.12). So the single row is kept for the canvases where it is the better shape, not merely the ones where it technically fit - which, with three pills filling under half the row, is every phone again. **The grid's cost is ~30 pt of height over the water**, paid now only under large type.

  **The mechanism is one number, not a measurement.** `ViewThatFits` picks a branch on its ideal width, so A's row reports **twice** the pills' own width and is rejected the moment the block would cross the midpoint. No `@State`, no first-frame flicker while a fraction is computed, and the threshold tracks Dynamic Type for free, because it is taken from the pills' measured width rather than from a constant restated at the call site. **The name can still force the step down** - the reported width is `max(2 × pills, name + gap + pills)` - and with three pills that second term binds again: on a 375 pt phone A leaves the name 177 pt, so a longer one takes the header down to B, where it has 225.

  **The name is naturally sized rather than greedy, and that is a scar.** An early version gave it `maxWidth: .infinity` beside the fixed pill row, so it accepted whatever it was offered and truncated - and a branch that always "fits" can never fail, so there was nothing to step down to and "Guppy" rendered as "Gupp…".

  **B is the floor, and that is what bounds the text block at about half the row without anyone hardcoding a half.** `ViewThatFits` renders its last branch even when that branch does not fit, so a 32-character name does not escape into a full-width line - it lands in B and truncates against the grid. On a 375 pt phone the grid takes 100 pt of the row's 335, leaving the text 225. *(There was briefly a third arrangement that stacked the pills under a full-width name; it is gone. It is what a long name used to reach, and a 32-character name spanning the screen above a floating row of pills looked worse than any ellipsis.)*

  **B earns its place on height, not width.** Wrapping the pills makes the block narrower (100 pt against 148) and taller (84 against 38), handing the text column 225 pt. The height is not a cost: the day counter moves up beside the grid and wraps inside space the pills had already claimed - two lines is 40 pt against the 46 the grid leaves under a 38 pt name. Free. Put the day counter back on its own line below and B becomes 104 pt tall for no gain. In **A** the day counter keeps its own full-width line below, which is why that arrangement stays 58 pt tall; capping it to match B would wrap it in the common case and cost every screen 20 pt for nothing. **The day line carries 7 pt of space above it**, set on the label rather than as either VStack's spacing so the two arrangements cannot drift apart; that spends A's height outright and eats into B's 46 pt of slack, so a wrapping locale grows the row by 1 pt - onto the water, which the creature re-centres in.

  **Where B breaks is the first split whose top row is at least as wide as its bottom one**, measured from the same capsule widths the pills draw at. A short row floating above a long one reads as a mistake rather than as a block - the same reason a paragraph's last line may be short and its first may not - and trailing alignment makes it worse, since the ragged edge then sits on the inside where the eye is and the top row looks indented from nothing. **This replaced an explicit two-counts-then-the-circles split**, which was ragged by its own rule - narrower on top than below - and wider than it needed to be once the crown arrived. The rule gives **100 over 38**, a break after two: Reminders and Sound over Share. **Taking the first satisfying split rather than any later one is what keeps it narrow**, since moving the break later only grows the top row.

  **The day counter must not drive the choice, and that takes a deliberate trick.** It is longer than the name in every locale - 182 pt in English up to ~203 in Italian, against ~52 for "Guppy" - so a text column reporting its natural width reports *its* width, and the arrangement would be chosen on how long a stage name happens to be. The layout would drop to the grid because of *"Giorno 27 · Embrione in cozza"*, which is absurd: that line is meant to wrap. `idealWidth: 0` takes it out of the no-proposal query `ViewThatFits` measures with, while `maxWidth: .infinity` still hands it the whole column to wrap in once an arrangement is chosen. Under the half rule it can no longer reach that far anyway - the longest day line is ~203 pt against A's smallest claim of 392 - so the trick is now a guard rather than the thing deciding the branch. Leave it: it is what keeps the choice a statement about the pills.

  **The name carries a trailing disclosure chevron**, and it is there because bold text over water reads as a heading rather than a control - the same failure as the long-press, one step less severe. The row's own vocabulary would be the stronger signal (a glass capsule matching the pills beside it) and does not fit: a capsule adds 16 pt of padding to a name that has 177 pt beside the pills in arrangement A on the narrowest phone. A chevron costs ~12 pt, is the standard iOS "there is more behind this", and is already the affordance on this screen's own steps-access row.

  **The pills are still a fixed block that never negotiates** - what changed is that the block now has two shapes. Two constants also shrank it when the name first took the line: on the 375 pt reference the row has 335 pt, and at the old 62 pt count-pill floor and 16 pt gap the pills took far more of them. At a 52 pt floor (one digit rather than two) and a 10 pt gap, the three take 148 (four with the Stats pill took 196, and five with the crown 244). The cost of the floor is that a count pill visibly widens by 10 pt at a two-digit count - the Reminders pill now, at ten enabled reminders, which almost nobody reaches. **Under that five-pill row a sixth pill cost 48 pt of arrangement A's 77 points of slack, leaving the name and its chevron 29** - which is why the creature's name became a button on the row rather than a pill in it (§3.12), and why the **morph button** (§3.7.1) went to the bottom row, where it is a circle carrying the creature's own art rather than a glyph, which is the one thing a 28pt pill could never have been. **The Premium crown paid that 48 pt anyway**, on the argument below, until the hard paywall took it out.
- **The pills carry no captions.** Each was a word under its capsule until the row reached five, at which point the labels stopped fitting and could not be made to. A caption's width budget is its capsule plus one gap - 54 pt under a circle - and *"Reminders"* measures 55.5 pt in English, 62.7 in Japanese, 69.8 in German and 73.2 in Spanish (11 pt `.caption2`, measured). Widening the gap does not rescue it: the widest gap a 375 pt iPhone can absorb leaves the row at 334 pt of the 335 available and buys 62 pt, which fits English and none of the other three - and Portuguese *"Compartilhar"* (68.0) was already wrapping under Share before the fifth pill existed. **No spacing fits every locale**, so the captions went rather than being fought for.
  - **What that cost was paid off at the source, not absorbed.** The one caption doing real work labelled its pill's *number* rather than its icon: *"Days active"* said that its count was lifetime active days and not the tank's day counter - a distinction it had to make because **"Day 1 · Fry"** sat inches away on the same row showing the same digit on day one - and **that count now lives on the Gallery's header** (§3.9), where it had room to say what it is; the Progress tab opened on it too until Goals met took its place (§3.19). A figure printed twice, once with room to say what it is and once without, is worth keeping only where it can be explained. The remaining three icons - bell, speaker, share - never needed a word.
  - **Every pill therefore carries an explicit VoiceOver label**, since there is no visible text to read off the screen and nothing to fall back on: `Tank.Pill.RemindersAccessibility`, `Tank.Pill.SoundOn` / `Tank.Pill.SoundOff`, `Tank.Pill.Premium`, and the Share CTA's own string. Dropping a caption removes it from sight, never from the accessibility tree.
- **Two capsule shapes, each pinned to an exact width, at a constant gap.** A pill carrying a count (Reminders) is a wide capsule; a count-less one (Sound, Share, and Reminders itself while no reminder is on) is a **circle** - a `Capsule` at equal width and height. A pill is exactly as wide as its capsule, so a plain row at a constant gap puts the capsules that same distance apart whichever shape each is. Letting a *capsule* size itself was a real defect once: the two-digit day count made one capsule wider than its neighbours and, once each is centered in an equal slot, that difference returned as slack in the gaps - one side of some, both sides of others, so the two icon-only pills drifted visibly further apart than the rest. **A count still widens its capsule**, because these counts are open-ended and "132" rendered as "1…" is worse than an uneven-looking row; that is safe now only because the row is a plain `HStack` rather than the equal-slot custom `Layout` it used to be, so two capsules sit one gap apart whatever their widths. The count's width is known up front rather than negotiated, because it is monospacedDigit. **Nothing shrinks to make the row fit** - that rigidity is what lets the top row treat the pills as a fixed block and decide where the day-counter line goes; a wider count just makes that block wider, and pushes the line onto its own row sooner. The capsule's **icon is pinned to a fixed width** as well, so the count's share doesn't depend on which symbol sits beside it: `calendar` measures 20pt against `drop.fill`'s 14pt, which is why the day count truncated at three digits while Water never did. Both tank screens get this from the shared `QuickStatPillsView`.
  - **Reminders** - a bell plus the number of **enabled** walk reminders; tapping it opens the reminders schedule (the times that fire the §3.6 walk reminders) straight from the tank. Enabled rather than total, because a switched-off reminder does not remind you and a pill reporting three while none of them fires is worse than no pill.
    - **They were water reminders until 3.0.0** (§3.6 has why). The pill, the sheet, its schedule and its door are the same; what changed is what a reminder asks for - a walk, stating the day's goal - and every name that is not a wire contract. **Three things kept their water names on purpose**: the schedule's file (`water-reminders.json`, which is what carries a schedule set up as water reminders over the update), the sheet's analytics ids (`water_reminders_*`, whose history a rename would split in two - rows before 3.0.0 are water reminders, rows from it are walk reminders) and its accessibility ids (`water-reminders.*`, the UI-test contract). The notification identifier prefix did change, to `pixfin.walk-reminder.`, because it is how a tapped push is classified; the old `pixfin.water-reminder.` prefix is still cleared on every re-schedule, so the first launch after the update removes the water reminders an older build queued rather than firing both.
    - **Zero is not drawn, which reverses the first cut.** With no reminder switched on the pill is the bell alone - a circle like its neighbours - and the count appears with the first one. The first cut showed "0", on the grounds that "you have none" was the state this pill most needed to report; but a 0 beside a bell reads as a badge for something missed rather than an empty schedule, and the bell alone already says where reminders live. VoiceOver follows it: the label still reads "Walk reminders", with no value at zero.
    - **This pill is the schedule's only door**, and its `tank_pill_reminders_tapped` carries `enabled_count` - the count behind the pill, zero included, though the pill itself draws it only from one upward - so the sharp question, whether it reaches the users with **no** reminders set, is answerable rather than just how often it is tapped.
    - **It leads the row**, because it is the one pill carrying a count, so the row reads count-then-actions.
    - **Active screen only** - a completed tank is a trophy, and nothing on it is worth a reminder.
    - **Each reminder names the companion, states the day's goal and carries the creature's picture, and its words are fixed when it is queued** (words in §3.6). The text is resolved in-process and baked into the request (§3.21), so it cannot change at delivery. **So they are queued as a rolling window of dated one-shot reminders, not one repeating each** (`WalkReminderPlan`): a repeating notification says the same words every day and cannot be skipped for one, and dated ones can say what is true on their day and leave out today's once its goal is met. The window is as many days as fit in `pendingBudget` (56 of iOS's 64 pending, leaving room for the trial reminder), capped at four weeks. **Only today's names the next stage**, from the same arithmetic as the line under the bar: it counts from the steps walked so far, and a later day's would assume walks that have not happened. The tank re-queues the window whenever a reading of the walk changes what the reminders would say (`WalkReminderPlan.Signature`: the goal, the day, whether its goal is met, the companion, the projection) and launch re-queues it every time, background launches included, so most days' reminders are rebuilt on their own day. Somebody who opens nothing and delivers no steps for longer than the window stops being reminded, which by then is the right answer. **The picture is the hero, not a stage sprite**, because the thumbnail is a small square (the container rule, §3.14). Onboarding's reminders page draws the same title and picture over a body made personal rather than literal - *"2,340 steps today. Next stage by Wednesday."*, the reader's own steps today read from Health on the way to the page (a stand-in 4,800 without access, since a denied read answers zero) and tomorrow's weekday, the shape a reminder on a running tank takes. The steps are drawn and dropped, never stored or sent. It queues its reminder with the plan's daily goal, again once the week is read if that moves it (`paceLoaded`). Before the tank has read any goal, and for somebody without step access, the body is the goal-free one, which is true whatever the numbers are. **The goal is formatted into the text, and the goal is a HealthKit-derived number**, which is fine here and nowhere else: the request stays on the device, owned by the notification daemon, and never reaches analytics.
    - **The sheet it opens says what a reminder is** - a description under its title, above the schedule: *"Pixfin can send a push notification at the times you choose, with a reminder to go for a walk and today's step goal."* Without it the screen was a "Reminders" title over a "Scheduled" heading over "No reminders scheduled", and not one of those three names the push notification or what it reminds you of - so the state every user meets first was the state least able to demonstrate what the screen does, and a device report of *"I opened it and I don't know what this is"* is what surfaced it. **It stays up once the schedule is not empty**, rather than being an empty state: the premise of a list belongs above it in both states, and a description that comes and goes reads as a warning rather than as a caption. The auth card below it is a different statement and keeps its own copy - that one says why the permission is needed, this one says what the screen is for.
    - **That card and onboarding's reminders page are the only places Pixfin asks for notification permission.** Onboarding's notifications page was removed with the tank-completion push (§3.6 / §3.10), and the reminders page that later took its place asks for the reminder the reader has just set, which is the better shape: the ask arrives when the user has just said they want reminders, rather than up front for a promise the app no longer makes.
    - **The card reads the permission three ways, because a declined one cannot be asked again.** It used to offer "Allow" whenever notifications were not on, and "Allow" calls `requestAuthorization()` - which iOS silently no-ops once the user has *declined*, so the button did nothing, forever. The dead end pre-dated the onboarding page's removal (anyone who declined there landed in it), but it used to be an unusual path and became the normal aftermath of saying no here. The sheet now reads `authorizationStatus()` (`.notDetermined` / `.denied` / `.authorized`) rather than a yes/no, and on `.denied` the same card - same title, a slashed bell, its own copy - offers **"Open Settings"** in place of "Allow". Declining the prompt swaps the card over in the same step, since iOS will not show the prompt twice.
    - **"Open Settings" lands on Pixfin's notification settings** (`UIApplication.openNotificationSettingsURLString`), one level deeper than the app's page that the Settings tab's notifications row opens (§3.17). That row serves every state; this button is only offered on a denial, and a denial means the app has asked before, so the notifications page exists and the user arrives on the switch itself. It is as prominent as the "Allow" it replaces, as onboarding's recovery buttons are (§3.10): the screen's reminders cannot work without it, and there is no second choice beside it to weigh it against.
    - **Coming back from Settings re-reads the permission**, forwarded by `TankFeature.foregroundChanged` (§3.3) - the sheet loads once, and nothing in the system reports a grant made in Settings. A return that finds notifications turned on drops the card and queues the schedule at once, as a grant from the prompt does, rather than leaving the reminders the user already had to start firing at the next launch. The re-read is refused while the load's own probe or the prompt is still answering: the system prompt takes the app inactive and back, so answering it is itself a return to the foreground, and a read landing first would report the prompt's grant as a change made in Settings.
    - **Three events measure the route**, and none existed before it, because the card that needed them did not. `water_reminders_open_settings_viewed` is the card's impression, counted each time it newly appears - found on load, drawn by declining the prompt, or found on a return - and never again while it stays up; `water_reminders_viewed` cannot stand in for it, since it fires before the probe answers. `water_reminders_open_settings_tapped` is the tap. `water_reminders_auth_changed { granted }` is a return that found the permission different, and `granted: true` after a tap is a recovery - the only signal that says the route works at all. All three carry the schedule pair, because the card meets two different people: one who declined before setting a reminder, and one whose schedule was running until they switched notifications off in Settings. A `reminder_count` above zero can only be the second, since Add stays disabled until notifications are allowed.
    - **The empty placeholder gains a second line pointing at the +**, which is worth a sentence because that button sits in the *leading* toolbar slot, where an add button is not conventionally looked for - so an empty schedule was a dead end as well as an unexplained one. Shown only while notifications are granted: the + is disabled until then, and pointing at a dead control is worse than pointing at nothing.
  - **Stats** - retired in 3.0.0, when its screen became the Progress tab (§3.0, §3.19): a tab carries its name, where this unlabelled chart pill was found by 24 of the 79 people who opened a tank in the 60 days before. Its ids, `tank_pill_days_tapped` and `tank.pill.days`, are never reused (Stack §11).
  - **Sound** - the in-scene ambient-audio toggle (§3.8.2). Count-less; its icon (speaker wave vs slash) and tint flip with state, and with no captions in the row the VoiceOver label is now the only place that state is spelled out in words. It moved into the pill row from a free-floating in-scene control during the full-bleed redesign.
  - **Share** - renders the **day-N progress card** (§3.9), postable on any day of the tank, as distinct from the completed screen's once-per-tank trophy portrait.
  - **Premium** - a crown, no count, opening the **standard** paywall sheet (§3.16) as entry point `tank_pill`, or `empty_tank_pill` when it is the empty state that drew it. **Shown only to users without a subscription, and on every screen but the completed one.** See *The Premium pill* below.
- **The Premium pill - the standing upsell, and the one pill gated on who is looking.** Every winning app in the cozy / habit cohort keeps a route to its paywall on the screen the app is opened on; Pixfin's paywall was reachable only by *hitting* something locked, by finishing a tank, or by going to Settings - so on the screen the app actually lives on there was no way to reach it at all. The crown is the missing standing route.
  - **Free users only.** A subscriber's row is exactly the four pills above - the control is **absent, not dimmed**, because there is nothing to sell somebody who has already bought and a greyed-out crown would be a permanent reminder of a decision already made. It is the same `Entitlement` the rest of the app gates on, read in one place (`TankFeature.State.showsPremiumPill`), so the pill and the analytics below can never describe different users.
  - **Every screen but the completed one.** That one already fires the guided paywall of its own accord at completions 1, 3, 6, 9 (§3.16), so a crown there is either a second ask seconds after a dismissed one or a sale button on a trophy - the same thing the morph button refuses to carry a price tag for (§3.7.1). A reversible call; the free-users-only half is not.
  - **The empty state carries it, which reverses the first cut, and it reports its own entry point.** *(Doubly historical now: the empty state itself is gone - the Tank tab with no tank is the new-tank flow's theme step, per §3.0 - so `empty_tank_pill` names a screen that no longer exists as well as a control that no longer does.)* That exclusion was "onboarding has just presented the paywall" - true for a few seconds and then not, since a user who declined it returns to this screen on every launch until they start a tank. It also contradicted the pill's own premise: the crown exists because there was no route to the paywall from the screen the app opens on, and for a user with no tank that screen *is* the empty state. It fires **`empty_tank_pill`** rather than `tank_pill` (§3.16) - the control is identical and the person is not, so the two are kept apart the way `gallery_locked_biome` is kept apart from `theme_locked`. It is **the only pill there** - there is no tank to remind about or to share, and the Stats screen is all zeros before a first tank exists - and it renders through the same `QuickStatPillsView` at the same corner inset as the tank screens' row, so the crown is one object seen on three screens rather than three that have to be kept matching.
  - **The standard sheet, not the guided pager - and this reverses the first cut.** The rule looked like *did the user hit a gate*: locked things open the sheet, volunteered taps open the pager, and on that reading a crown belonged with the Settings card and onboarding. The rule underneath it is really *what is the user asking* - the pager answers "what is this", the sheet answers "what does it cost" - and somebody who reaches for a crown has already decided to look at the price. **Re-tappability is what settles it.** Onboarding and the Settings card are met once; this pill is on the screen the app is opened on, so the same person can tap it on any day of a fortnight-long tank, and standing a pitch they have already read between them and the prices every time is the wrong trade for a permanent control. (The guided flow keeps the three placements whose readers genuinely have not seen the pitch.)
  - **Trailing, after Share**, which is the one position that costs nothing. The row already reads counts-then-actions and a purchase is the outward-most action there is - but the deciding argument is the transition: inserted mid-row, every pill visibly reshuffles the moment somebody subscribes, where at the end subscribing simply drops the last one and leaves the others where that user last saw them.
  - **Yellow, and it is the only pill here whose tint is not semantic.** Every other glyph takes the colour of what it reports (water blue, reminders teal, stats orange); a crown reports nothing and has to be *found*. Accent-blue would also sit it beside Share in the one place the row cannot afford two identical circles, since the two are now neighbours. The glyph is `crown.fill`, the same one the Settings premium card wears, so the app's two standing premium surfaces are one thing seen twice.
  - **What the crown costs.** It takes the single row from 196 pt to 244, which matters on exactly one phone: on a 440 pt Pro Max a subscriber's 196 clears the 200 pt half and gets the single row, while a free user's 244 does not and gets the grid. In B it moves the break from after two pills to after three, widening the block from 100 pt to 148 and narrowing the text column on the narrowest phone from 225 to 177. The block gets no *taller* - the crown joins the second row rather than starting a third.
  - **No tap event of its own, which is a deliberate asymmetry with the other pills.** `paywall_viewed` fires on the sheet the tap seats, carrying the entry point already, so a `tank_pill_premium_tapped` would be 1:1 with it and would double-count the top of the funnel. Reminders carries an event because it opens something the paywall funnel cannot see. What the crown needs instead is a **denominator** - its two entry points are the only ones gated by nothing at all, so unlike the seven that fire on something locked its tap count is not already an intent signal, and *"does a standing upsell button get tapped"* is unreadable without knowing how often it was on screen. **`tank_viewed` therefore carries `is_premium`** (Stack §11): one `tank_viewed` with `is_premium: false` on anything but a completed tank **is** one impression of the crown - the empty state included - by construction, since the pill and the property are the same Bool read off the same slice.
  - **How to read the result.** Impressions are `tank_viewed` where `is_premium` is false and the tank is not complete - the same condition the crown is drawn on, so an empty-state view counts as one impression exactly as an active tank does, and `species_id` being absent is what tells the two apart on that side; taps are `paywall_viewed` where `entry_point` is `tank_pill` or `empty_tank_pill`; conversions are `paywall_purchase_succeeded` on the same filter. **Every impression is an app somebody actually opened:** a HealthKit step delivery or a message from the watch relaunches a terminated app in the background and the tab loads with nobody looking, so the tab reports nothing until the app first becomes active, and a relaunch nobody opens counts no impression at all (Stack §11). **Read the two surfaces separately before summing them** - that is the whole reason they are two cases. **Compare it against itself over time, and against Settings, never against the gated entries** - a locked-theme tap is made by somebody who already wanted the thing, so its conversion rate is a different quantity and a lower rate here is not the same finding. If the tap rate comes back at nothing, the crown is costing 48 pt of the top row for no return and the row goes back to four.
  - **Impressions recorded before the covered-load fix count a fresh install's empty state twice.** Finishing onboarding seats the guided paywall before the tab mounts, so the tab loads under the sheet - and it reported `tank_viewed` anyway, then reported it again on the reveal when the sheet closed. A device log showed the pair. Every fresh install that saw the empty state therefore contributed two crown impressions for the one it had, which reads the empty state's tap rate at about half its real value. A tab that loads under a paywall now reports nothing until the sheet closes (Stack §11), so subtract one empty-state impression per `onboarding_completed` from earlier builds before comparing them with anything later.
  - **`tank_viewed` from builds through 2.1.2 includes launches nobody opened.** The tab reported itself from every load, background relaunches included, and PostHog on 2026-09-13 put 423 of the previous fortnight's 622 `tank_viewed` in sessions that never reached the foreground (Stack §11). No `tank_viewed` on record carried `is_premium` by then, and the crown and the foreground gate are both in 2.2.0, so the crown's own impression count starts clean. The inflated rows matter wherever this rate is set against earlier tank-tab numbers - opens per day, active days, retention - and those have to be filtered first, with the recipe in Stack §11.
- **Completed-tank screen - two pills** in the same top row: **Sound · Share**. It is the active row minus Reminders (a finished tank is a trophy, and nothing on it is worth a reminder), which leaves two count-less circles. The **Share** pill here renders the matured-creature portrait card and presents the system share sheet; Share moved into this row from a bottom button, so the completed screen's bottom holds only the "Start a new tank" CTA. Every pill on both screens renders through the *same* `QuickStatPillsView` component, so the two rows are one object rather than a matched pair. The completion share reads `TankFeature.State.shareableRecord` - the archived `GalleryRecord` if resolvable, else one derived from `currentTank` - so it works even when the archived record isn't in `galleryRecords` (mirrors the completion stats' defensive fallback; the DEBUG in-memory gallery resets on relaunch while the completed tank persists).
- **"Creatures raised" is no longer a Home pill.** Tapping it only switched to the Gallery tab - which the tab bar already reaches - so it was pure duplication and was removed (along with its `openGallery` delegate + `tank_pill_creatures_tapped` analytics event). The lifetime creatures-raised count still lives on the Gallery lifetime-stats header (§3.9) and the watch snapshot.
- **Liquid Glass pills** (per Stack §3.0): each pill is a `glassSurface(in: Capsule(), interactive: true)` capsule (the SharedUI glass helper) inside a `GlassEffectContainer`; concentric corner radii match the surrounding tank card. A glass fill is render-only and provides **no touch hit-region**, so each pill carries `.contentShape(Rectangle())` - without it only the icon/number glyphs registered taps, leaving dead zones in the capsule padding (the material→glass hit-testing gotcha noted in Stack §3.0). Because the pills sit over the water scene, their icon / number text uses `sceneOverlayForegroundStyle` (brightness-adaptive dark/white) rather than plain semantic colors (Stack §3.1.1).
- Each pill is **tappable** to its detail surface: **Reminders** → the walk-reminders sheet, **Sound** → toggles the soundscape in place, and **Share** → the system share sheet (the day-N progress card on the active screen, the creature portrait on the completed one). The count-bearing Reminders pill opens the screen its number came from; the circles are actions.
- *(A further subscriber-only pill showing "Days remaining in this seasonal pack" was considered alongside seasonal drops - both deferred to v2 backlog per §6. A decor-unlock pill returns if §3.13 ships.)*
### 3.16 - Paywall presentation

**The paywall is the door, and the tour's last pages are its first.** Premium is not a set of gates scattered across the app: anyone without a subscription meets the paywall, and nothing inside the app opens one (§4). Its shape is Brainrot's (§3.10): a page of value, then one page of prices, and after a cancel at Apple's payment sheet Brainrot's exit offer over both. `PaywallFeature` draws two presentations: **guided**, the pages every gate opens, one at a time, and **standard**, the prices page alone, which no entry point opens any more, kept because `PaywallView` still draws it and freemium-era rows report it.

**The pages**, in order, skipping any whose condition does not hold (`PaywallFeature.State.guidedSteps`). An arrival after the first page shown reports `paywall_step_viewed { step, direction }` with these ids. **Two pages sat between the walk page and the prices in the 3.0.0 TestFlight builds** - the free week's offer (`trial_offer`) and the promise of a reminder (`trial_reminder`) - and both ids are retired: the prices page says the free week itself, and its timeline makes the reminder's promise.

| Page | Id              | What it is                                                                            | Shown when                               |
| ---- | --------------- | ------------------------------------------------------------------------------------- | ---------------------------------------- |
| P0   | `value`         | *"Who will you walk with?"*: the carousel of every creature, each tank choosable      | The new-tank gate only                   |
| P1   | `walk`          | *"Walk with {name} and reach 8,000 steps a day"*: the reader's week beside their plan | Always, first unless P0 is shown         |
| P2   | `plans`         | The prices: a wall of every creature over two plan cards, on one screen               | Always, last                             |
| P3   | `special_offer` | The yearly plan at $22.99, 80% off monthly, over the whole paywall                    | Every real cancel at Apple's sheet       |
| P4   | `hand_off`      | The purchase starts the companion's tank                                              | A purchase, a restore or a redeemed code |

**One page at a time, and only by a button.** A page moves on by its own button. The one page with a page behind it, the walk page after the carousel, has a back arrow in the navigation bar; the first page has nothing behind it, and the prices end the flow with **no way back**, as Brainrot's do. Each page arrives with the tour's push, a cross-fade under Reduce Motion, and only the page in front is drawn. Up to 2.3.0 the pages were a paged `TabView` with dots under every page and a swipe between them. The swipe went so that a reader moves on by the button that says what the next page is for, as through the whole tour before it, and the dots went with it.

**The gate.** Three moments shut it, and they are what `PaywallEntryPoint` names:

- **`onboarding_completed`**: a fresh install finished the tour (§3.10). The id kept its meaning through the hard paywall, so the one series with history before it is unbroken. It opens on the walk page with the companion the tour chose.
- **`launch_gate`**: the app opened with no tank running, or with a subscription that lapsed since the last launch. Nobody asked for it, which makes its conversion rate the closest thing to a cold measurement the funnel has. It opens on the walk page, with the tour's companion while no tank has been started on the install - a reader who left on the tour's paywall and came back - and with nobody chosen once one has: a lapsed subscriber has raised the tour's creature already, and chooses on the theme step after buying.
- **`new_tank_gate`**: the flow asked to move forward without a subscription - *"Start a new tank"* on a completed tank, or Continue on the theme step with no tank (§3.0). This reader has just watched a creature mature and asked for another, the warmest the funnel ever sees anyone. The one gate that opens on the carousel (P0), to choose who the next tank will be.

`PremiumGate` makes *anyone who can see the app has everything* an invariant, and nothing past the gate draws a lock, a premium badge or a route to a paywall - not even in the seconds before StoreKit answers on a fresh install (§3.10), when the gate holds and the app is drawn as it will be once the answer lands. **There is no ✕, and the full-screen cover has no dismissal gesture**: a purchase, a restore, a redeemed code or grace are the only ways out. An inert ✕ shipped for a release and was worse than none, since a button that visibly does nothing reads as a bug. A pending purchase (Ask to Buy) keeps the cover up, since it has granted nothing yet. The What's New sheet an update owes is never asked for while the gate is held or up: it waits, unrecorded, and goes up a beat after the gate clears (§3.22).

**The cover goes up only over the Tank tab, so the gate brings that tab forward.** SwiftUI presents a tab's modal only while that tab is selected. Measured in a standalone copy of the app's tab and sheet structure, on the iOS 26.5 and 27.0 simulators: a cover seated with another tab showing waited, unseen, until the Tank tab was next selected, while one seated with the Tank tab showing went up at once - taking down a share sheet or a sheet over the tabs, or waiting behind a sheet from the tank's own screen until it closed. A held gate settling can find the reader on another tab, having moved on while StoreKit answered, and it left Progress, Gallery and Settings open to them until they next tapped the Tank tab. So while the paywall is up, `AppFeature` keeps the Tank tab selected, and the tab it leaves closes its sheets (`hardGateShut`) announcing nothing, since nothing behind them is revealed. Left to SwiftUI, a sheet closed to make room for the cover has its binding written back after the cover is up, and Settings answers that write by announcing itself. A replay closed this way still re-reads permission state (§3.3).

**Grace.** An existing user with an unfinished tank is let past with full access until that tank is done: a paywall that repossessed a creature somebody is four days into raising is the punishment §5 principle 1 rules out. The gate is not asked again when that tank completes, so a tank that matures while its owner watches keeps its celebration, and the paywall arrives at the next launch or the next tank. A new user can never award themselves grace, since grace comes from an unfinished tank and starting one needs premium; neither rule is safe to relax alone. Somebody inside their grace has no in-app route to subscribe, by design: the gate brings the paywall to them.

**Retired with the freemium gates:** the tank's Premium crown pill (§3.15), the completion paywall at ordinals 1, 3, 6 and 9, the morph sheet's upsell line, Settings' premium-card route (§3.17), and the paywall behind every locked tap. The locks themselves outlived those routes, as what the app drew before StoreKit answered, and went in 3.0.0: the locked theme and scene cards, the Gallery's locked biomes and free gallery cap, and the Encyclopedia's locked sections, with the premium flags on themes and journeys that drove them. Nine analytics ids and a property went with the gates and the locks (Stack §11).

**The new-tank gate is the second chance after a lapse.** At plan pace a first tank takes about eight days, longer than the free week, so somebody who cancels during their trial finishes raising their creature and meets `new_tank_gate` straight after it grows up. The special offer (P3, below) is the second chance at the price, every time a reader backs out of Apple's sheet.

**The walk page (P1).** Brainrot's first paywall page (§3.10), with the reader's own numbers: what walking with the companion would do for them, before the price. It is the first page of every paywall but the new-tank gate's, where it follows the carousel.

- **A card of two columns**, the reader's walking now and where their plan takes it, with the companion grown up and floating in its carousel tank, which rides its top edge between them: *"Your week"*, the last seven days' average over a bar a day, beside *"Your plan"*, 8,000 steps a day *"In about 6 weeks"* over a week of bars at the plan in the green a met day takes. Every number is the plan page's own arithmetic (§3.7.3): the week's average and the goal it sets (`StepPace`), and the rise of about 500 a week to 8,000 (`WalkPlanProjection`), said in weeks rather than as a date, which a caption would have to agree with in Italian. A plan past 8,000 from its first day holds its own goal *"Every day"*.
- **Without a week** (no Health access, a new phone) the left column is *"Your start"*: day one at the goal the tour's activity answer sets (`DailyWalkGoal.starterSteps`, 5,000 for a reader never asked), its bars drawn as outlines, since nothing was measured. The week is read first on `.onLoad`, ahead of the prices, and the card is drawn as a placeholder until Health answers, so the first frame is never a plan the reader's week is a moment from replacing.
- **The headline** says where the plan goes, the target in the accent: *"Walk with {name} and reach 8,000 steps a day"*, *"...stay above..."* for a reader who already walks it, and no-name forms without the tour's name.
- **Three rows**, a picture each, drawing the companion where the app really does: its first stage beside its last, *"Every step grows {name}"*, with the days it takes at the plan (*"At your pace, it grows up in about 8 days"*, and no number past two weeks); the widget and the watch on its biome's water, *"Always in sight"*; and four other creatures, *"A collection to keep"*, with the catalog's count.
- **The proof is the research, not reviews.** Where Brainrot puts its stars and a review count, the page names the study the target comes from, the one the plan page's *How we set it* describes: 15 studies of 47,471 adults, The Lancet Public Health, 2022. Pixfin has no reviews to quote and would not print a count it could not stand behind (§3.10); a real review quoted word for word may join it once there are some.
- **Continue buys nothing** and leads to the prices, with the paywall's small print under it: Terms · Privacy · Redeem a code (`PaywallSmallPrint`), here rather than under the prices because every gate passes this page on its way to the price. The page names no price, and nothing on it is reported but its arrival: every number on it is a HealthKit-derived measurement of the reader.
- **It stands under the status bar, and the rows give way where it does not fit** (`PaywallWalkLayout`). The page sits in the middle of the screen wherever it fits, and starts just under the status bar where the middle would put it higher. Laid out from the screen's top edge, as the page is, it used to put the companion's tank under an iPhone 12 mini's notch. Where it does not fit, the three rows take the height the card, the headline and the research leave and scroll in it, the last row showing in part so it is plain there is more: on a 12 mini, two rows and about half the third. The rows are what gives way because a reader can scroll to them without losing the tank, the plan or Continue. Only where that would leave them less than about a row and a bit, on an SE or at the larger text sizes, does the whole page scroll, the rows whole, so one scroll view never sits inside another.
- **On an iPad it is drawn larger** (`PaywallWalkPage.pageScale`, the paywall's rule in `PaywallPageScale`, which the prices page shares): every size on the page, the type with the tank, the bars, the rows and the gaps, up to half as large again, as far as both the width and the height allow - half as large again on a 13-inch iPad, about 1.4 times on an 11-inch one, less on its side. It used to stand at a phone's size in a column under half a 13-inch screen's width. Every phone draws it at its own size, since the page grows from 600 pt across and no phone is that wide; a reader whose text is already larger gets less of it, and the larger accessibility sizes none. The type is set at its larger size (`paywallFont`), still following the reader's text size, rather than magnified, which would leave it soft. The bar under it, Continue and the small print, keeps its size.

**The trial is promised only where it can be started.** `SubscriptionProductInfo.isTrialAvailable` holds when the yearly product carries a free-trial introductory offer **and** the Apple ID is still eligible for it: eligibility is spent once per subscription group, so a lapsed subscriber sees the same offer and cannot take it. `State.showsTrial` gates the one place that names it, the prices page's timeline; the special offer reads its own product's answer, which shares the group. It is **optimistic until the product fetch lands**, since the trial is the shipped offer and copy switching on after the fetch would make the eligible majority watch it appear; a failed fetch stays optimistic, and Apple's sheet states the real terms either way. The 7 is the yearly product's introductory offer: if that ever changes length, every trial string changes with it.

**The trial reminder** is the second kind of push (§3.6), and the promise the prices page's timeline makes. It is a scheduled local notification, so nothing has to be running when it comes due. It is queued when a yearly purchase starts the free week, or the special offer's purchase its three free days, before the purchase hands back, whatever the notification permission; but the timeline promises it only while notifications are on, and otherwise names the last free day instead (below). It comes at the reader's walk time (10:00 without one), on the latest day that still leaves two days before the week ends - a day and a half before the offer's three days end, since two would be their first hours (`TrialReminder.Trial`) - and names a deadline a day before the end, rounded down to the hour: Apple charges a renewal within the last 24 hours, so *"cancel any time before then"* would be false for the last day. It names the tour's companion, or *"your companion"*, never a species (below), and its words are resolved when it is queued. Its identifier, `pixfin.trial-reminder.yearly`, is never among the walk reminders' prefixes, so no walk-reminder re-schedule removes it; launch takes it down only on StoreKit's definite no (`freeTrialRenewal()` answering `.wontRenew`), and a tap opens the tank. Nothing is queued for Monthly, a week already used, a restore or a redeemed code. **Known gaps:** a reinstall during the week loses it, and a restore queues no other; a time-zone change moves it to the walk time in the new zone while its words keep the old zone's deadline; and neither a Debug build, whose notification service is a mock, nor the sandbox, whose week lasts three minutes, can show it, only a Release build over a real week.

**The prices (P2).** Brainrot's main paywall page (`PaywallPlansPage`), and **it fits an iPhone 12 mini's screen without scrolling.**

- **A wall of every creature** across the top (`CreatureWall`): three rows of tiles, the first starting just below the status bar, under the navigation bar's Restore, each tile a creature's hero art in a still tank of its own biome's water, drifting in alternate directions after a 1.5 s hold, and never under Reduce Motion. The creature the reader chose holds still in the middle row, ringed as the carousel marks a choice but with no name on it. **The tiles are Brainrot's size**, measured off its paywall: about 2.9 across a row at 1.65 to 1 (`tilesAcross`, `aspect`), so about 92 pt tall on a Pro Max and 78 on a 12 mini, where Brainrot's are about 90 on its; filling the wall made them half as big again on a Pro Max and left the page no room. **The headline and the plan cards hang under the rows, as Brainrot's do** (`PaywallPlansLayout`), while *"Cancel anytime"* and the button stand on the page's floor and the timeline sits midway between the monthly card and *"Cancel anytime"*. The height the rows leave first widens the gap under them to Brainrot's, 36 pt, about 44 to the headline's capitals, and the rest opens evenly either side of the timeline, where Brainrot has its review: about 60 pt each side on a Pro Max. **The wall is what gives way**: where there is no room the parts close up to their least gaps, 16 pt under the wall and 15 either side of the timeline, and the tiles shrink to fit three rows - about 54 pt on an SE - and the wall draws fewer rows only where the text grows past three that can be read (`minTileHeight`); at the accessibility text sizes the page drops the wall and scrolls. **Where the status bar ends is read off the window**, and so is the home indicator's strip (`PaywallView.windowSafeArea`): inside the navigation stack the safe area counts the navigation bar in with the status bar, and the guided flow lays its pages out from the screen's top edge to its bottom one. A fixed reach up past the page's top ran the wall under the status bar on a Pro Max, with height enough for a fourth row.
- **On an iPad it is drawn larger** (`PaywallPlansPage.pageScale`), as the walk page is: the headline, the plan cards, the timeline, *"Cancel anytime"* and the button, disc and all, with the gaps between them, up to half as large again as far as the width and the height allow, against the room this page wants under the status bar at a phone's size, about 800 pt. That makes its scale the walk page's on an upright iPad, where the width decides both, and within a few hundredths of it on one on its side, so the words do not jump in size from one page to the next. **The wall's tiles grow with the page, not with the screen** (`CreatureWallLayout.widestPhoneWidth`): sized as across the widest phone's 440 pt at the page's scale, about 138 pt tall on a 13-inch iPad and 128 on an 11-inch one, the gaps between them and the drift growing with them, so a wider wall shows more creatures - four and a bit across a 13-inch iPad. Sized across the screen, as a phone's are, a 13-inch iPad's tiles were 215 pt tall and three rows took half the screen over words at a phone's size. Every phone draws the page exactly as before. The button grows here where the walk page's pinned Continue does not: at a phone's height under cards half as large again it would be the lightest thing on the page.
- **The headline is Brainrot's**: *"Choose your"* over *"Pixfin Plan"*, the second line in the accent as Brainrot colours *"Brainrot Plan"*, the same for every reader and every plan. Each language words the plan as its plan cards do (*"Pixfin-Abo"*, *"offre Pixfin"*), and Japanese keeps it to one line. It said *"Start your free week with {name}"* until it was made Brainrot's; the free week is offered by the timeline.
- **Two plan cards, Brainrot's copied exactly, since they were A/B tested at length**: Yearly first and preselected under *"Most popular"* - true: the yearly plan is the one subscribers have chosen - with *"Yearly Plan"* over *"12mo • $44.99"* and *"$3.75/month"* as its big figure; then *"Monthly Plan"* at *"$9.99/month"*, its card as tall as the yearly one under its banner, as Brainrot's is, with its name centred where the yearly card has two lines. The picked card in the accent, the other in grey. **The one App Review risk**: Apple asks for the billed amount to be the most prominent price, and the per-month figure is the bigger one here; if review objects, swap the two figures' sizes, not the layout. Lifetime is no longer sold (§4).
- **Composed prices go through the product's own `priceFormatStyle`.** The price a month is the yearly `price` over twelve, never parsed from `displayPrice`, and formatted in the storefront's locale: a style built from the currency code alone once drew `US$59,88` beside StoreKit's `$29.99`.
- **A timeline where Brainrot quotes a review** (`PaywallPlansTimeline`), since Pixfin has none to quote (§3.10), centred between the monthly card and *"Cancel anytime"*. With the free week: *Today*, full access; *In 5 days*, we remind you; *In 7 days*, the year's price. With notifications off the middle stop is *In 6 days*, cancel free until then, since no reminder could show. With no free week - Monthly picked, or the week used - *Today*, the price; *Every month* (or *year*), auto-renews; *Anytime*, cancel in Settings. Every offered plan's timeline is laid out hidden behind the one shown, so picking a card changes the words and never the wall's size.
- ***"🐠 Cancel anytime"*** over the button, where Brainrot puts its brain. An error or a restore message takes its place.
- **The button says Brainrot's *"Continue"***, whichever plan is picked, as the walk page's does. It said *"Start my free week"* or *"Subscribe"*, on the argument that the one tap that costs money should say so, until a product call made it Brainrot's; the plan cards, the timeline and Apple's sheet say what it costs. The companion rides it as a disc. **It does not pulse**: it carried the app's last attention pulse, which went with the old words (Stack §3.1.1).
- **No small print under the button**, as Brainrot has none: Terms · Privacy · Redeem a code are on the walk page (P1), under its Continue. Apple asks the purchase flow for each plan's name, length and price where it is sold, which the cards carry, and for working links to the Terms and the Privacy Policy, which every gate passes on the walk page on its way here; should App Review want the links beside the button, they come back under it. The standard sheet, which draws the prices alone, keeps them under its button. **The button stands clear of the home indicator**, its bottom where the window's safe area ends, 34 pt up on an iPhone with Face ID, as Brainrot's does, and 16 pt up on an SE.
- **Restore at the navigation bar's trailing end**, and for a returning subscriber the way out. It stood at the leading end, Brainrot's top-left, until a product call moved it across. The trailing end had been kept empty because a close button is looked for there and the gate has none; Restore is a word, not a ✕.

**Names, never species, in composed words.** A name the tour gave is a proper noun and needs no article; a species name is a common noun, which needs one that agrees with it in five of the nine languages. So the walk page's headline and the trial reminder say the tour's name or a no-name form (*"your companion"*, *"your first tank"*, *"your next tank"*), and a button's words never change with the chosen creature: *"Continue with the jellyfish"* is the edit to refuse. The creature rides P0's Continue and the purchase button as a disc instead (`ChosenCreatureLabel`), drawing the adult-stage sprite as the carousel drew it, by product call.

**Choosing on P0, and the hand-off (P4).** Before any paywall the reader has been through the tour and chosen a creature on its companion page, so every paywall opens on that choice rather than asking again (`PaywallFeature.tourCompanion`) - every one but the new-tank gate's, whose reader has raised that creature already and picks the next here. The carousel draws every creature in a tank of its own, each in a journey from its own biome with no two neighbours sharing one, and choosing is optional and one tap: a reader who chooses nobody picks on the theme step after buying. After a purchase, a restore or a redeemed code **the companion's tank is already running**, in the water its carousel tank was drawn in, under the name the tour gave it or its species' suggested name, and in its own colouring, both changeable from the tank (§3.12, §3.7.1); the tour's reader also gets the widget how-to for the places they ticked once the tank first shows (§3.17). It skips the new-tank flow by product call, since opening the flow on the choice read as the app asking again, and it is guarded on `canStartNewTank`, so a lagging entitlement cannot re-raise the gate and a running tank is never replaced. It reports itself as a tank confirmed at the naming step does (`tank_created`, then `tank_viewed`), so `tank_created` also counts tanks no `theme_picker_confirmed` preceded. Nothing is kept of a choice without a purchase.

**The special offer (P3)** (`PaywallSpecialOfferScreen`). Brainrot's exit offer, made Pixfin's, by product call in 3.0.0: it reverses §4's old rule against an exit discount, and it replaced an offer of the monthly plan made once, in the timeline's place.

- **When**: every genuine cancel at Apple's sheet, from either plan (`PaywallFeature.opensSpecialOffer`), laid over the whole paywall rather than presented from it, so it goes up while the sheet is still on its way down. Not a one-off, so nothing on it says it is. **Only a genuine cancel opens it** (`PurchaseResult.userCancelled`): a `storeKitCancelled` means the sheet never opened (Stack §8), and a discount offered to somebody never shown a price means nothing. Never before StoreKit has priced it, which takes the plain *"Purchase canceled."*
- **What it sells**: `pixfin.subscription.yearly.discount` (`SubscriptionPlan.yearlyDiscount`), a yearly subscription of its own at $22.99 with **3 days free**, in the Pixfin Premium group, so nobody holds it beside the yearly plan and a reader who has had the free week gets no free days here. A product rather than an offer on the yearly plan: a promotional offer needs a signature from a server Pixfin does not have, and the yearly plan's one introductory offer is its free week. Apple's subscription settings list every product in a group, so a subscriber could switch to it there.
- **The page**: *"SPECIAL OFFER"*; a white card, *"80% OFF"* over *"FOREVER"* - forever because the product renews at its own price; the monthly plan's price struck beside the offer's price a month (*"~~$9.99~~ $1.92/month"*); the plan as Brainrot's card under *"Lowest price ever"* (true: the yearly plan launched at $29.99), with no check; one button, *"Claim my offer"*, tinted, the companion's disc on it; then *"3 days free, then $22.99 a year"*, or *"$22.99 a year, renews automatically"* for an Apple ID with no free trial left, and *"🐠 Cancel anytime"*. The button and the words under it stand on the page's floor, and the plan sits centred between the button and the price line. The close button stands at the top trailing corner and goes back to the prices. Brainrot's *"I'd rather pay full price"* is the one thing deliberately not copied.
- **80% is measured against the monthly plan, and the struck price is the monthly plan's**, so both describe one comparison: $22.99 over twelve months against $9.99 is 80.8% less. Against the $44.99 yearly plan it is only 49%, so striking $44.99 under *"80% OFF"* would be the mismatch both reference offers make.
- **The card always says 80%, by product call** (`PaywallSpecialOffer.discount`). It was worked out from StoreKit's prices and rounded down until it read 79 on a test phone whose prices arrived without their cents ($22 against $9, most likely Xcode's test prices read in a region that writes decimals with a comma), and a storefront whose two prices Apple sets separately could land it a point either side of 80. Fixed, it is true only while the offer costs at most a fifth of twelve months of Monthly, so **each storefront's prices have to keep it there**: check them in App Store Connect whenever a price changes. `PaywallFeatureTests` holds the US prices in `App/Pixfin.storekit` to it.
- **The water is `firefly-dusk`'s**, purple, with fireflies rising where Brainrot draws sparkles, darkened at the top so its white type holds in Light mode.
- **Analytics**: `paywall_special_offer_shown { plan }` beside `paywall_purchase_cancelled`, `plan` the plan cancelled from, with `$screen: paywall_special_offer`; the claim reports as the funnel's own `paywall_subscribe_tapped` and purchase outcome with `plan: yearly_discount`; `paywall_special_offer_closed`, then `$screen: paywall`, on the close. `paywall_recovery_shown` and `paywall_recovery_accepted` are retired (Stack §11).

**Offer codes.** *"Redeem a code"* in the walk page's small print, and *"Have a code? Redeem it"* under the carousel's Continue (P0), open Apple's offer-code sheet: a quiet link, so it does not hint to everyone else that a discount exists. The sheet reports nothing, so the paywall reads the entitlement when it closes (and once more a second later, since that read can beat the transaction listener) and closes itself as a purchase would. It uses the iOS 16 `offerCodeRedemption(isPresented:onCompletion:)` on purpose: the iOS 27 form hands the transaction back, and finishing it belongs to the app's one listener (Stack §8). A redemption link is still the better thing to give a creator's audience, since it redeems before the app is opened. `paywall_redeem_code_tapped` carries `step` on the guided flow, `paywall_redeem_code_succeeded` is inferred from the read-back, and the plan and offer are on `offer_code_redeemed`.

**Analytics.** The special offer's events are in its own section above. Every step of the funnel carries `entry_point` (a required `PaywallEntryPoint`, so a new gate cannot report itself as an old one), `presentation`, the tank in hand as `tank_id` and `tank_ordinal`, `chosen_species_id` once a creature is chosen, and `acquisition_source` from the tour's answers, all merged in `PaywallFeature.funnelProperties`, which the dismissal reads too; the legal links are not steps and stay bare. There is no growth stage, since the gate only goes up over no tank or a finished one, and the impression omits `is_premium` and `plan`, which would only log their initial values. `theme`, `species_id`, `card`, `variant_id` and `morph_entry_point` named the lock on freemium rows, and none is reused on this funnel. `paywall_benefit_viewed { benefit, position }` measured how far down the old prices' benefit rows a reader got; it is retired with them, and `benefit` with it. **Reading the funnel:** `paywall_step_viewed` carries `direction`, `forward` or `back` on the arrow, and a drop-off curve reads the forward arrivals, since a return is to a page already counted; rows up to 2.3.0 carry none. A `paywall_viewed` that already carries `chosen_species_id` opened on the tour's choice - the tour's own paywall, or a launch gate before any tank. `paywall_creature_chosen { chosen_species_id, position }` is P0's choice, the new-tank gate's (rows from before the walk page come from the launch gate too), and `onboarding_companion_chosen` the tour's; choosers self-select, so a gap between those who choose and those who do not is an upper bound on what choosing adds.

### 3.17 — Settings screen

- **Source:** the steps-garden precedent's Settings layout ("How to Add Widget" help modal, HealthKit status row). Its subscription card at the top is the one piece Pixfin does not carry (below).
- **No subscription block.** Settings opened on a Pixfin Premium card, with Restore purchases and Redeem a code under it, until 3.0.0. The hard paywall is now the one place the app sells or restores (§3.16), and a subscription is managed where every other one is, in Apple's own settings, so the block went whole: a card that states a plan and opens nothing is a paywall point with no door. Restore stays on the paywall and the tour's first page, and Redeem on the paywall.
- **Layout (top to bottom, grouped sections with HIG-stock List inset style):**

```
WIDGETS                                 How to add → the How to Add Widget sheet: tabbed, pictured steps for the Home Screen and Lock Screen widgets and, on an iPhone, the watch app
└── [medium] [small]                        → the reader's own tank as the home-screen widget draws it, live; a tap opens the same sheet

PERMISSIONS & PRIVACY
├── Apple Health             · Connected    → opens the Health app when connected; while not, the Health access guide (§3.3), then iOS Settings
└── Notifications            · Enabled      → opens iOS Settings (there is no in-app per-category screen; the walk reminders and one trial reminder leave nothing to sort)

APPEARANCE
├── Appearance          · System            → in-app System / Light / Dark selector (default System — follows the device); persisted via @Shared(.appStorage("appearanceMode")), applied app-wide by RootFeature via .preferredColorScheme (§3.18)
├── Theme                                   → routes to ThemePickerFeature (§3.8)
└── Language                                → opens the system per-app Settings pane, where iOS surfaces "Preferred Language" (§3.21). A footnote states that iOS restarts the app on change; the row is a deep link only — there is no in-app language switcher

SOUND
└── Ambient sounds            · Off          → toggles the per-journey soundscape (§3.8.2); off by default, mirrors the in-scene speaker

HELP
├── Replay onboarding tour                  → runs the tour's first page, Health and the plan (§3.10)
└── Send Feedback                           → in-app feedback sheet → support email (§3.20)

ABOUT
├── What's New                    · New     → pushes the changelog screen (§3.22): every release worth reading about, newest first. Carries a "New" badge while a release sits above the version last read
├── Website                                 → pushes the public landing page (`https://rjlabs.app/apps/pixfin/`) as an in-app web screen titled **Pixfin**, in the app's own language (§3.21), with a share button in its navigation bar. Same `HostedWebPageView` the two legal rows below use - see the notes under this block
├── Privacy Policy                          → pushes `LegalDocumentView` (`SharedUI`) — a SwiftUI `WebView` (iOS 26 WebKit) loading the unlisted page `https://rjlabs.app/pixfin/v2/privacy.html`. The page is `noindex` and linked from nowhere on the site (not discoverable by browsing rjlabs.app), so legal copy can be revised without an App Store release; the native inline title + system back chevron wrap the web content (read-only leaf: no close button, no delegate, no `openURL` — it stays in-app, never punts to Safari).
├── Terms of Service                        → pushes the same `LegalDocumentView` (Terms variant → `.../pixfin/v2/terms.html`)
├── Write a Review                          → deep-links to the App Store review composer (`https://apps.apple.com/app/id6778206531?action=write-review` — the live App Store ID, hardcoded as `SettingsFeature.appStoreID`) via `@Dependency(\.openURL)`. **Not** `SKStoreReviewController`: a deliberate Settings tap should always reach the full review sheet, whereas the in-app prompt is rate-limited (≤3/365 days) and may silently no-op. The in-app `requestReview()` prompt still owns the *automatic* rating moment at first-tank completion (§3.7.1 step 6 / Stack §15); this row is the *manual* path.
└── Version                                 → read-only row showing the marketing version (`CFBundleShortVersionString`)

DEBUG (development builds only)
├── Reset the tank                          → the running tank back to its first day: the same creature, no steps, not complete
├── Add 5,000 steps              · 12,500   → trailing: the tank's steps
└── Finish the tank                         → walks the tank to the end of its budget, which completes it
```

- **The Website row stays in-app, and opens per-language.** *In-app*, because nothing in Pixfin punts a page of its own out to Safari - the row pushes the same web screen the legal rows do. That screen is now **`SharedUI.HostedWebPageView`**: the `WebView` + progress bar + pre-load background that used to live inside `LegalDocumentView`, lifted out so the two callers share one implementation rather than a copy each. `LegalDocumentView` is a thin wrapper over it, so the legal rows are unchanged; the difference is only which URL and title go in. The one thing the Website row does **not** get is `LegalDocument`'s version-pinned base (`/v2/` since 3.0.0) - that rule exists so a shipped build keeps reading the pages written for it, and a marketing page is meant to keep changing under every build. *Per-language*, because the site ships **one real URL per language** rather than one page that switches at runtime (`/apps/pixfin/`, `/apps/pixfin/de/`, and so on for the same nine the app is localized to), and it does **no server-side language negotiation**, so the bare URL is always English and the app is the only thing that can route a German reader to the German page. `SettingsFeature.websiteURL(forLocalization:)` maps the app's resolved localization onto the site's path segment, which is lowercase BCP-47 and so disagrees with the app's codes twice over: the app's `pt` is the site's **`pt-br`**, and both Chinese scripts lowercase (`zh-Hans` -> `zh-hans`). The map is **total** - `en` and anything unshipped fall back to the base URL, so a localization the site hasn't published yet lands on an English page rather than a 404 - and a test locks all nine, because a wrong segment is a 404 the app itself cannot detect. The same App-Store-locale to site-segment map exists on the site's side (its `tools/pixfin/storefronts.mjs`, which the landing pages' screenshot render reads, Part IV §1); this one is keyed by *app* localization instead, since that is what `Bundle` reports.
- **The in-app web screen hands two kinds of link back to the system, and both were live dead-ends.** `HostedWebPageView` is chrome-less by design - a back chevron and nothing else - which makes it a good place to read one page and a bad place to browse, so `HostedWebPageLinkPolicy` decides per navigation what it will not load itself. **App Store links** (`apps.apple.com`, plus the pre-2019 `itunes.apple.com`) load *perfectly well* in a `WebView` - as Apple's **web preview** of the listing, whose Get button does nothing useful here - so the rule is keyed on the host rather than on whether the load succeeds; handed to the system, the same URL opens the App Store app. The landing page's download button is that case. **Schemes that name another app** (`mailto:`, `tel:`, `itms-apps:` …) cannot be loaded at all and fail silently, so the tap just looks broken - and this is not hypothetical: **both legal pages carry a `mailto:` contact link**, in `/pixfin/v1/` and `/v2/` alike, and the support page carries another, so the Privacy and Terms screens had been dead-ending on it since they shipped. Fixing it in the shared view fixes it everywhere at once. The hand-off list is **explicit rather than "anything that isn't http"**, so the schemes the web view uses internally (`about:`, `blob:`, `data:`) can never be cancelled by accident, and an off-site *page* still loads in place - the policy is not "anything that leaves the studio site". The decider resolves its opener through `@Dependency(\.openURL)` rather than `@Environment(\.openURL)` because it has to exist when the `WebPage` is built, before the view has an environment to read.
- **That screen is titled `Pixfin` and carries a share button, and both are decided per caller rather than in the shared view.** The title is the *brand*, not the row's "Website" label: a navigation title names the place you have arrived at, and the two disagree on purpose - the row says what it opens, the screen says what you are looking at. It is `Text(verbatim:)` rather than a catalog entry, since "Pixfin" is the same word in all nine locales and there is nothing for a translator to do. The **share button** is attached by Settings at the destination site, not built into `HostedWebPageView`, so the legal screens do not inherit it - there is nothing to send anyone from an unlisted terms page. It shares **the link, not a card**, through a second operation on the sharing service (`shareURL(_:)`) rather than another `ShareContent` case: every case there renders to a card and this one has no pixels, so folding it in would give `renderImage` and `caption` a branch each with nothing to return. **No caption rides along** - the inverse of the card rule in §3.9, and for the same reason. There the caption is the message and a URL would displace the card; here the link *is* the message, and the page's own Open Graph title, description and image are what the receiving app unfurls. It shares whichever localized URL the screen is showing, so a German reader sends the German page.
- **The page hides its own header inside the app, and the marker is a user agent rather than a query parameter.** That landing page carries a sticky brand bar - the Pixfin wordmark, in-page links, and a Download button - which is three redundant things at once here: the screen already has a native bar titled **Pixfin**, the reader has the app, and Download is an App Store link this screen hands straight to the App Store app. Worse, the wordmark links to `rjlabs.app/`, so tapping it walks a chrome-less view onto the studio homepage with no way forward or home. So `HostedWebPageView` sets `applicationNameForUserAgent` to **`Pixfin`**, and an inline script in each page's `<head>` adds an `in-app` class that hides `.site-header`. **A query parameter was the obvious marker and is the wrong one**: the page's own language switcher and its wordmark link are bare paths (`/apps/pixfin/de/`, `/`), so a German reader tapping *Deutsch* would land on a page carrying no parameter and get the header back - inconsistent, which is worse than never hiding it. A user agent travels with every navigation inside the view instead. **Failure degrades to today's rendering rather than breaking**, since a page that never sees the marker simply looks the way it does in a browser - which is also exactly what the `/pixfin/v1/` and `/v2/` legal pages do, as they carry neither the header nor the script. Browsers are untouched: only the app sends the marker, so the header and its Download button are still there for everyone reaching the page on the web, which is where that CTA is doing its job. The nine pages are **generated** from `tools/pixfin/build-pages.mjs` in the web repo, so the `<head>` script is edited there and the pages re-rendered, never hand-edited; the CSS rule is hand-maintained in `pixfin.css`. The marker string is pinned by a test on this side, because a rename compiles fine here and silently un-hides the header over there.
- **About section — deltas from the earlier spec.** Legal docs live *inside* About (Privacy Policy + Terms of Service) as pushed screens, so there's no separate LEGAL section. Each is a `LegalDocumentView` embedding a SwiftUI `WebView` that loads an **unlisted page on the studio site** (`rjlabs.app/pixfin/v2/{privacy,terms}.html`, `noindex`, linked from nowhere) — an in-app web view, not a `SafariViewController` and not an external-browser `openURL`. (This supersedes the earlier "Pixfin hosts no website → native text screen" design, now that the studio site exists.)
- **The page path is version-pinned, and that is load-bearing.** A build hardcodes one URL per document for its entire lifetime, so a page change made for the build in front of you also reaches every build already on the App Store. That is not hypothetical: adding the in-page language picker + translated articles broke the shipped build, which had only ever rendered the English-only page. The unversioned `rjlabs.app/pixfin/{privacy,terms}.html` is therefore **frozen English-only** to keep serving those builds the shape they shipped against, **`/v1/` carries the localized pages for the builds up to 2.3.0, and `/v2/` for the builds from 3.0.0**.
  - **A new segment is for a change the builds on the current one must not see, and there are two kinds.** `/v1/` was a change of *shape*. `/v2/` is a change of *content*: 3.0.0 removed water logging, so it reads steps from Apple Health and writes nothing there, the creature grows from walking alone, using the app needs a subscription and Lifetime is no longer sold. Every 2.x build still logs water, writes it to Health and has a free tier, and needs the `/v1/` policy and terms that say so; editing `/v1/` in place would have made both pages false for every installed 2.x build.
  - **`/v2/` also says what else 3.0.0 does with data and money:** the onboarding tour's answers stay on the device and only those §3.10 lets leave reach analytics, the plan's goals are estimates rather than health advice, and the hard paywall's terms, Lifetime and grace included (§3.16).
  - **The "revise legal copy without shipping an update" property is unaffected.** A copy edit that is true of every build (an address, a processor, the governing law) still goes straight out, mirrored into every path; one that describes what a build does goes only into the segment that build reads. **Publish a new segment's pages before any build pointing at it reaches a tester or App Review, then bump `LegalDocument.baseURL`; never reshape a segment builds are already pointing at.** `LegalDocumentTests` pins the exact URLs, so the bump is a conscious edit rather than a one-character slip.
  - **The support page and the store description's legal links follow the same split from 3.0.0**, through the per-version metadata rather than the binary (Part IV §3).

  The spec's old *Contact Support* row is realized as **Help → Send Feedback** (§3.20); *Store Page* (open the App Store listing) is **not shipped in v1.0** - only *Write a Review* deep-links to the store.
- **The Widgets section opens the screen**, so the widget is in view the moment Settings opens, on the iPhone 12 mini too, with nothing scrolled. The medium and the small widget are the shipped widget view (`TankWidgetShowcase`), drawn from the tank, its steps and today's walk through the widget's own projection (`WatchTankSnapshot.make`), so they show what the Home Screen shows, follow a step delivery while on screen, and turn the day over at midnight. They take the 12 mini's canvases (329 x 155 pt, 155 pt) on every device. The medium one comes first because it draws the numbers (the stage, the tank's steps, today's count and time left) and fits whole on the 12 mini; the small one after it runs past a phone's edge, and the row scrolls. A tap on either, or on "How to add", opens the How to Add Widget sheet, counted as `settings_widget_preview_tapped { family }` and `settings_widgets_how_to_add_tapped`. They replaced the Help section's "How to add a widget" row, which opened the same sheet further down; its `settings_widget_guide_tapped` is retired, so Settings' doors to the sheet read that id before the change and these two after it.
- **"How to Add Widget" sheet** - directly borrowed from the steps-garden precedent. Critical because the home-screen widget is the killer feature (§3.1) and most iOS users don't know the long-press → Edit → search → add flow. A tab per place, each a numbered list of iOS 27's steps, one action each, with a close button: the Home Screen's five and the Lock Screen's six, and on an iPhone the watch app's three (open the Watch app, tap Apps at the foot of My Watch, tap Install beside Pixfin under Available Apps). An iPad keeps two tabs, having no Watch app. Every step shows the screen it happens on, drawn in code inside a drawn iPhone (SharedUI's `PhoneMockup`, which onboarding's first page turns) in the reader's language and appearance, with the reader's own widget in it; other apps are stand-in tiles with bars for names, and the system's words are iOS's own, read from the iOS 27 runtime. **On an iPad the pictures are of an iPad** (`PadMockup`, page one's on an iPad), around iPadOS 27's own screens measured off recordings of the Simulator's iPad Pro 13-inch: Add Widget opens a gallery with the apps in a sidebar, where Pixfin is tapped rather than searched for, and the Lock Screen's Add Widgets waits near the foot of the screen, so four steps' words have iPad forms (their `.Pad` keys). The watch app's steps stay an iPhone's, since the Watch app is on the iPhone. The tank opens the same sheet (`WidgetGuideUI.WidgetGuideSheet`) once, a beat after the tank first shows following the purchase the onboarding tour led to, for the places the reader ticked on the tour's placement page, the watch app's only when they ticked the Apple Watch.
- **Apple Health status row** - surfaces the one permission Pixfin uses, Steps read: a green **"Connected"** when steps are readable and **"Not connected"** when they are not, resolved via `stepsReadAccess()` (Apple hides read-auth status). **Until a steps answer is known the row reads "Checking…"** and the guidance footnote is hidden. `stepsAccessible` is optional, and a read that could not open Health's store (a locked device, §3.3) leaves it as it was, so an open question never renders as "Not connected" - which would send someone into the Health app to fix a permission that may well be on. HealthSync's launch probe pushes an answer in long before the row can be opened, so this is what a locked device leaves behind rather than a loading state anyone normally sees, and a tap on the row while it holds reports `settings_health_kit_tapped` with no `granted` at all. **Tapping it depends on the answer.** While steps are not readable it puts up the Health access guide (§3.3), the step-by-step path through iOS Settings every Open Health in the app opens, and its Go to Settings is counted as `settings_health_guide_settings_tapped`. Connected, or still "Checking…", it opens the **Health app** (`x-apple-health://`), where a connected user manages what Pixfin reads. The guide replaced a footnote under the row naming the path in the Health app (*"Allow access in Health > Profile > Apps > Pixfin"*), which a reader had to remember across the app switch. The row re-resolves on every return to the foreground (`SettingsFeature.refreshStatus`, sent by `AppFeature` - §3.3), so a toggle flipped during that trip to Health shows on the way back rather than on the next launch; the Notifications row gets the same re-read for a trip to iOS Settings.
- **No "Tracking & Ads" row** — Pixfin is ad-free with no third-party tracking, so there's nothing for users to re-prompt or reconfigure here. One less Settings entry and one less compliance surface.
- **Replay onboarding tour** — runs the tour's first page, the Health page and the plan (§3.10), asking no questions. Useful for users who never reached Apple's Health sheet, or who want to re-read their plan. **Closing it, by any route, re-reads permission state the way a return from the background does** (§3.3): the replay's Health prompt is presented over the app, so a grant made in it would otherwise leave this screen's rows and the tank's connect prompt on the old answer until the app next left the foreground.
- **No destructive data actions** — Pixfin does not expose Reset / Delete / Clear-progress controls. Progress is permanent: completed creatures stay in the gallery forever, and in-progress tanks must run to completion (per §3.7.1's "mid-tank abandonment — not allowed" rule). This aligns with §5 principle 1 (*never punish the user* — a self-inflicted progress wipe is still a progress wipe). Right-to-deletion requests are handled out-of-band via Contact Support.
- **Localized via String Catalog** (per Stack §3.3) — every section header and row label lives in `Localizable.xcstrings`.
- **Liquid Glass treatment** on grouped list backgrounds (per Stack §3.0).
- **The DEBUG section closes the screen in a development build, and no other build has it.** A DEBUG build reads Health from `MockHealthKitService`, which holds no steps until something puts them there, so these rows are how a tank moves at all. It dates the steps it is given and, like HealthKit, counts only those walked after a tank started: it used to give one total back whatever the start, so a tank begun after a finished one opened with the old tank's steps on its bar. They are requests Settings hands to `AppFeature` (`SettingsFeature.Delegate`), since the tank and its step count are other features'. The steps go through HealthSync the way an observer delivery does, so the tank takes them as it takes a walk: held while it is off screen, and travelled to, stage-ups and all, on the way back. The reset is a new tank carrying the old one's creature, name, colour morph, scene and ordinal, so the bar, the stage-ups and the step anchor all start over, while the day keeps the steps already walked; it never ships, so it is not the destructive control the no-reset rule above forbids. The section sits outside `SettingsScreenContent`, which is what the snapshot suites render, and its labels are `verbatim` so the String Catalog never picks them up. **The same builds never show the tank's connect prompt** (§3.3) in the running app: the mock reads as no access whenever it holds no steps, which is every fresh tank and every relaunch. It is gated on the dependency context rather than on the build, so the tests, which build in DEBUG too, still cover it.

### 3.19 - Progress tab

The plan the onboarding tour promises (§3.10), kept: the second tab (§3.0, which has why it earned one), where the reader sees where their plan started, where it is today, where it goes, and what the walking has bought. It follows the reference app's Progress tab (§3.10), on a plain ground rather than water, since charts need a steady one. It replaced the Stats sheet behind the tank's chart pill in 3.0.0.

**The cards, top to bottom.**

1. **Goals met.** How many days since the plan started met that day's goal (*"12 goals met"*), and this week in the tank's today's-walk rings: a check for a met day, how far a short day got, and an empty track for a day to come or one before the plan. Before the first one it reads *"Walk your plan today and it counts here."*
2. **Your plan.** Today's goal, the one under the tank's steps bar, with today's walk beside it; a bar from the plan's starting goal to 8,000 a day, or, for a plan that started at 8,000 or past it, the plan page's scale in its place (§3.10); and the plan page's *"8,000 steps a day by …"* and *How we set it*, counted from today.
3. **Plan progress.** The goal on every day since the plan started, then the plan page's rise from today to 8,000, dashed, under *"35% of the way"*, its start and the target named (*"Start: 4,800"*, *"Target: 8,000"*). The rise always starts from today, so the chart never draws a gap for being behind.
4. **Your companion.** The running tank's creature at every stage it has reached, each dated the day the tank's steps reached its line, and the next stage's *"by Thursday"*; a finished tank reads *"Seraph grew up in 7 days"*. No tank, no card. It is a record, so nothing on it is tappable.
5. **Your steps.** A week against each day's goal, a met day in the rings' green, with the week's average a day; a menu picks this week or one of the three before it.
6. **Changes.** The average a day over the last 7, 30 and 90 days, and since the plan started, each against the same span before it. A span with fewer than three days with steps is not compared.
7. **Activity level.** The last 30 days' average on Tudor-Locke and Bassett's five bands (Sports Medicine, 2004), under Pixfin's gentler names (*Getting started* to *Very high activity*) in one deepening blue, with a pointer for the reader and one for the plan. It leads with where the plan takes the reader (*"Your plan takes you to moderate activity"*) rather than where they are, and each name describes the activity, never the person, whose gender is unknown (§3.10).
8. **Activity calendar.** A month heatmap of steps, with the days that met their goal checked.
9. **Personal bests.** Best day, week and month, with a *New* tag on a record whose day, week or month ended in the last seven days (the month in progress ends today) and has 28 days with steps before it, so a new phone's first weeks do not call every record new; a tie keeps the older record, since equalling one is not setting it.
10. **Tank records.** Fastest tank, most creatures in a month, biggest tank and most-raised species, from the archived roster.

**Share** posts the plan as a card in the reader's own voice: *"My plan"* over today's goal, the rise since the plan started when there is one, the plan's bar (or its scale, as Your plan draws it), the goals met over this week's rings, and the companion. It never states a drop or a zero, and it is disabled until there is a plan to post.

**Without step access** every steps card shows the same prompt to open the Health app, and a read that could not open Health's store waits rather than prompting (§3.3). The prompt's impression counts once per visit to the tab (Stack §11).

**How far down anyone reads.** Each card reports the first time in a visit it is half on screen (`progress_card_viewed`, Stack §11), so whether ten cards are too many is decided on how many visits reach each one, before any card moves or goes.

**Rules that must survive.**

- **No streaks.** The tour promises none to lose: Goals met only ever goes up, and Personal bests lost its longest streak in 3.0.0.
- **Only honest numbers.** Every number is arithmetic the app already does (the tank's daily goal, `StepPace`'s average, the plan page's projection) or names its source on screen, as Activity level names its paper. The goal on any day is worked out in one place (`WalkPlanHistory`), the way the tank sets today's, so the tab and the tank never show two goals; and a sentence two screens say is one string in `SharedUI`.
- **Nothing red, and nothing missed** (§5 principle 1). A day short of its goal shows how far it got, a drop is stated in secondary ink, and nothing counts down.
- **The plan's start is a date, never a number.** `@Shared(.planStartedOn)` is seated once, after the launch restore so that a reinstall gets its old start back, and never overwritten. That day's goal is worked out again from Health, so steps a Watch syncs late can move it a little.
- **One read.** Every card slices one read of daily steps over ten years, and a return, or a step delivery with the tab in front, reads the last eight days again and merges them in. Your companion's days are a second read beside it, from the tank's start, so they add up to the tank's own count.
- **Health numbers never ride an event.** No step count, average, goal, percentage, band or number of goals met is sent, not even bucketed, nor whether a record is new, which is a Health measurement in one bit (Stack §11). The share card is the reader's own choice to post.
- **No locks.** Everyone who can open the tab has premium (§3.16), so every card draws for everyone.

**Not copied from the reference:** the day streak and its badges, and the Milestones screen; progress photos, since Your companion is the growth record and there is nothing to upload; weight, BMI, calories and macros, since Pixfin reads steps and nothing else; the goal chart's range selector, since the line starts where the plan did and every range would draw the same line for months (revisit once plans are that old); changes coloured as verdicts; and the floating "+", since there is nothing to log.

### 3.18 — Light + dark mode support

- **Source:** standard iOS HIG expectation; system-wide Appearance preference users expect every well-built app to honor.
- **Default behavior:** Pixfin follows the user's **system Appearance setting** (Light / Dark) by default — the HIG-compliant baseline. **Settings → Appearance** adds an in-app override: a **System / Light / Dark** selector (default **System**, which defers to the device). The pick persists via `@Shared(.appStorage("appearanceMode"))` (an `AppearanceMode` enum, device-local — not CloudKit-mirrored) and is applied app-wide by `RootFeature` through a single `.preferredColorScheme` at the window root, so it drives every SwiftUI surface (chrome, sheets, the SwiftUI water backdrops) and propagates the trait to the SpriteKit scene. No per-app-appearance auto behavior beyond honoring this pick.
- **Every surface verified in both modes:**
  - Chrome (tab bar, toolbars, sheets, buttons, lists, alerts) — automatic via SwiftUI semantic colors
  - Liquid Glass material adapts automatically (Apple system behavior on iOS 26)
  - The SpriteKit aquarium scene adapts: water tone, light caustics, and ambient color shift to feel right against both backgrounds. Sprite atlases stay shared (line art and base shading read the same in both modes), but the scene's tonal / lighting layer changes.
  - Widget and watch complications render correctly in both modes
  - Onboarding, paywall, encyclopedia, settings — all tested in both modes
- **No hex literals anywhere in code** (per Stack §3.4). All colors come from SwiftUI semantic tokens or named asset-catalog entries with both Light and Dark variants defined.
- **Snapshot tests capture every screen in both modes** (per Stack §10) — regressions caught at PR time, never in TestFlight.
- **Marketing assets:** the App Store screenshots and previews are Dark, one appearance (Part IV §1): the preview's glow and bloom read best on dark water, and the star's Freshwater is pale in Light.

### 3.20 — In-app feedback

- **Realizes the §3.17 "Contact Support" intent** as a structured in-app flow rather than a raw `mailto:`.
- **Reachable from Settings → Help → "Send feedback."** `FeedbackFeature` is its own SPM target (Stack §4.1), presented as a sheet — the same `@Presents` + `.ifLet` wiring Settings uses for the paywall and onboarding.
- **One free-text message + Send.** No category picker — the user types a bug or idea in a single growable field; Send stays disabled until the message has non-whitespace text.
- **Delivery rides the user's own mail.** Pixfin has no backend (§1, Stack §5), so Send opens Apple's mail composer (`MFMailComposeViewController` behind `MailComposeService`, Stack §2.4) pre-filled to **support@rjlabs.app**, subject "Pixfin Feedback." With no Mail account configured it falls back to a `mailto:` link, then to an error alert surfacing the support address.
- **Diagnostics ride as an attached file, not in the message** - `pixfin-diagnostics.txt` (app version + build, iOS version, device model, locale), attached through `MailMessage.attachments`, so the composer opens on the user's own words rather than a block of metadata under them; the pattern is Cal AI's support email. The device model maps the `hw.machine` identifier (e.g. `iPhone18,2`) to a friendly name ("iPhone 17 Pro Max"), falling back to the raw code for unrecognized hardware. The file stays in English in every locale, since support reads it. **The `mailto:` fallback appends the same text as a footer instead**, because a `mailto:` URL cannot carry an attachment. No user-facing toggle.
- **Privacy:** the footer is environment-only and non-PII (no `UIDevice.current.name` — that's PII, and generic since iOS 16). Consistent with §5 principle 6 and the "Data Not Used to Track You" nutrition label (Stack §14).
- **Analytics:** a `feedback` screen plus `feedback_send_tapped` / `feedback_sent` / `feedback_cancelled` / `feedback_failed` / `feedback_dismissed`, and `settings_feedback_tapped` on the Settings row.
- **v1.0 status — shipped.**

### 3.21 — Language switching

- **Pixfin ships nine localizations** — English, German, Spanish, French, Italian, Portuguese, Japanese, Simplified and Traditional Chinese (Stack §3.3). Language follows the device, with a per-app override.
- **The override is iOS's, not ours.** Once a build ships more than one localization, iOS automatically adds a **Preferred Language** picker to the app's own pane in Settings.app. Pixfin adds no in-app language switcher — Settings → Appearance → **Language** is a *deep link* to that pane (`UIApplication.openSettingsURLString`), present purely for discoverability, with a footnote noting iOS restarts the app on change.
- **Why not an in-app switcher.** iOS terminates and relaunches the app when the per-app language changes, so every process — app, widget extension, watch app, complication — comes back up in the new language *together*. A live in-app switch cannot match that:
  - **Extensions are separate processes.** The widget (§3.1) and watch app (§3.4) have their own bundles and would keep rendering the system language, so the home screen would disagree with the app. Nothing in-app can reach them.
  - **Notification copy cannot follow a live switch at all.** See the delivery-language finding below — the copy is resolved in-process at schedule time, so a live switch would leave every queued reminder in the old language until it was re-queued.
  - **Whatever is still resolved eagerly stays in the launch language.** The view layer was converted to deferred lookup (Conventions §14.2) so most surfaces *would* follow a live switch, but the leftovers - the name a paywall-started tank is given, share text, accessibility labels - would not, and a partial switch is the failure mode being avoided.
- **The failure mode being avoided** is a partial switch: chrome flipping while the widget, watch, and queued notifications disagree. A rare, deliberate action is better served by a restart that is consistent everywhere than by an instant one that is right in only some places. Revisit only if review evidence shows users can't find the system picker.
- **Notifications ignore the per-app override — resolve in-process, then reschedule.** `NSString.localizedUserNotificationString(forKey:)` looks like the right tool for a repeating reminder, since it defers the lookup to delivery. It is actively wrong here: the delivery-time lookup is performed by iOS's notification daemon against the **system** language, which does not see Pixfin's Preferred Language. Measured directly, on the water reminders that walk reminders replaced - scheduling resolved *"水分をとりましょう"* and the banner still arrived as *"Time to hydrate"*. So walk-reminder copy (§3.6) is resolved in-process with `String(localized:)` and baked into the request, which gets the app's language right but leaves the request stale after a switch. The staleness is closed by **rescheduling every reminder at launch** — cheap (it cancels and re-adds the same requests, and no-ops when none are set), and always correct, because changing the override restarts the app. The day's goal the text states is formatted at the same moment and goes stale the same way, which is why the tank re-queues the schedule whenever the goal moves (§3.15).
- **Analytics:** `settings_language_tapped` on the row.
- **v1.0 status — shipped.**

### 3.22 - What's New

- **Reached from Settings → About → What's New**, pushed onto the Settings stack. Every release worth reading about, newest first: the version number over a card of that version's lines, each line an icon, a short title and one sentence.
- **Store-less, on the `LegalDocumentView` precedent.** It is a read-only leaf with no interaction beyond scrolling, so it carries no reducer and no close button - the system back chevron is the way out, exactly as it is for Privacy, Terms and Website. The tap that opens it is recorded by Settings as `settings_whats_new_tapped`, which is the same information a `$screen` event would carry.
- **Its own SPM target rather than part of `Settings`** (Stack §4.1). The content grows by a handful of strings every release and would otherwise swamp that feature's chrome catalog; and a future auto-present on the first launch after an update wants the catalog without going through Settings.
- **Three kinds of line, and the distinction is load-bearing rather than decorative:** `feature` (a sparkle, in the accent tint), `improvement` (an upward arrow) and `fix` (tools), the latter two secondary. A reader scanning for *what can I do now* has to be able to skip the fixes, which is the whole reason the kind is modelled instead of left to the copy. The icons are `accessibilityHidden`, so each row's VoiceOver label restates the kind in words ahead of the title - a glyph is not a label. **Entries within a release are ordered by kind**, features first and fixes last, which is what makes that skipping possible: on a release the size of 2.2.0's thirteen the reader can stop at the first wrench rather than reading to the bottom to find out there was nothing else new.
- **One entry per release may carry an illustration, and at most one.** `ChangelogEntry.isIllustrated` draws a picture under that row, resolved as `changelog-<slug>` from the target's own `Assets.xcassets`. It exists because a sentence undersells exactly one kind of change - a colour morph *is* a colour, and no wording of "five real bred varieties" does what showing them does - and it is capped at one per release because the point of a picture is that the eye lands on it, which two of them cancel. `ChangelogCatalogTests` holds both the cap and the resolution: **a missing image is the quietest failure on this screen**, quieter than a missing string, since an absent key at least draws itself while an absent imageset draws nothing at all and the row just looks like every other row.
- **The 2.2.0 illustration is a crop of the colour-morph sheet, and what it leaves out is the point.** It keeps the hero creature and the selector strip - the whole pitch, "your fish, in a choice of colours" - and drops the status bar, the close button, the variety's name, its provenance line, the facts and the CTA. Cutting the text is not tidiness: the app ships nine languages and an inline changelog image is not localized, so an English caption inside it would be visibly foreign on eight of them. The division of labour is therefore **text carries meaning, image carries appeal** - the row's own localized title and description say "real bred varieties" in the reader's language, and the picture only has to show the colours. Follow that rule for any future illustration.
- **The illustration's tile is a fixed light surface in both appearances**, which is a deliberate exception to the no-hardcoded-colour rule (Stack §3.4) rather than an oversight of it. The artwork is a light-appearance capture whose own ground is white to its edges, so an adaptive tile would open a dark seam in the rounded corners in Dark mode; the hairline is pinned dark to match, since a `.separator` hairline would be light-on-light there and vanish exactly where the tile most needs an edge. Same class of decision as `ThemeBackdrop` pinning its dark stops: the surface is not adapting, so nothing drawn on it may. It is width-capped at 420pt so an iPad's ~900pt card gets a figure rather than a poster, and centred there: held to the leading edge it left more than half the card empty beside it.
- **Entries are keyed by a frozen slug.** `ChangelogEntry.id` is kebab-case, globally unique across releases, and resolves `Changelog.<id>.Title` / `.Description` - the same id-as-key-segment convention `Species.<id>.Name` uses, and it carries the same hazard: a key that does not exist is *drawn on screen* rather than failing, so a shipped slug is never renamed. `ChangelogCatalogTests` fails on a missing string in any of the nine languages, a duplicate slug, an out-of-order date and an empty release.
- **A version with nothing user-facing is omitted, deliberately.** 2.1.2 and 2.1.3 both shipped and neither is listed - both were analytics-only. A line reading *"bug fixes and performance improvements"* teaches the reader nothing and teaches them to stop reading the screen, which is the one failure this screen cannot afford. Reversible: adding the release to the catalog makes it appear.
- **There is no release date, deliberately.** Three reasons, and the third is decisive. The only date available is the *tag* date, which is not the day the build cleared review and certainly not the day a given user received it, so it would present an approximation as a fact. It does not do the job readers actually want either - nobody navigates a changelog by date; they want *is this new to me*, which is a version and seen-state question. And §6 plans two- to four-month gaps between feature releases, which makes a months-old date at the top of the screen the **designed** steady state rather than a warning sign: the one thing a date buys, a liveness signal, inverts exactly when it would matter. The version alone locates the reader against Settings' Version row, which is the job nothing else on the screen can do. Reference designs split on this and the one that omits dates is the one to follow here.
- **The version heading is `.title3`, not `SettingsSection`'s footnote label.** The card is Settings' (rounded material, same radius) but the header is not: a settings header is a small uppercase category label above rows that carry the meaning, whereas here the version is the only thing separating one release from the next and has to out-weigh the `.body` entry titles inside the card.
- **A "New" marker, and it is the reason the screen gets opened at all.** `@Shared(.appStorage("lastSeenChangelogVersion"))` records the newest version the reader has been shown; every release above it is badged, and so is the Settings row that leads to them. Without the row badge the marker would be inert - you would have to already have decided to look before it could tell you there was something to look at - so the badge is the feature and the on-screen markers are its payoff. One `NewBadge` component, exported from the `WhatsNew` target, draws both: a badge that meant one thing in Settings and looked like another on the screen it opens would read as two unrelated things.
- **The tap snapshots before it records, and that order is the whole mechanic.** `.whatsNewRowTapped` copies the recorded version into `whatsNewSeenUpTo` and *then* writes the newest version, handing the screen the boundary as an init parameter. Reading the shared value live instead would clear every marker in the same frame the screen appeared. The badge behind the reader clears immediately, which is correct - they are on their way to the thing it points at.
- **An unrecorded version means "nothing is new", not "everything is".** That is the state of a fresh install and of any build predating the key, neither of which has *missed* a release; the other reading would badge all six releases at once for everyone on the build that introduces the screen. So `AppLaunch` records the current version once, over an empty value only - nobody is shown a badge today, and the *next* release becomes the first thing that can be unseen. Seeding at launch rather than in `SettingsFeature.onLoad` is deliberate: a write inside the reducer would make every existing `.onLoad` test depend on whatever the ambient `UserDefaults` happened to hold.
- **The key is device-local and must never be CloudKit-mirrored.** "Have I read this" is per-device by nature; syncing it would mark a release read on a phone because it was opened on an iPad.
- **Versions compare component-wise, never as strings.** `"2.10.0"` sorts *before* `"2.9.0"` lexically and after it as a version, so a string compare would silently stop badging on the first double-digit minor. Pinned by a test.
- **It auto-presents on the first launch after a major or minor update, and never after a hotfix.** That split is the point: the badge is the quiet channel and the sheet is the loud one, so somebody who updated to 2.2.1 for a crash fix is not handed a changelog on launch, while somebody who updated to 2.3.0 has new things to find. `Changelog.hasUnseenFeatureRelease(since:)` compares the `major.minor` prefix only; the badge keeps using the looser `hasUnseen`, so a hotfix still badges. **A suppressed hotfix deliberately does not record the version** - leaving it alone is what keeps its entry badging, and what makes the next feature release present that hotfix *and* itself.
- **It is decided once per process, when the app screen has loaded AND the scene has been active - in either order - and the second half is the load-bearing one.** `.onLoad` cannot mean a screen exists, because the app delegate dispatches it on every launch, including one that connects no scene, so `AppView` also sends `.appScreenAppeared`. But a screen existing is not someone looking at it: a HealthKit step delivery or a watch message relaunches a terminated app in the background and SwiftUI builds the app screen anyway, so deciding on that load would set a flag nobody can see and record the changelog as read against it. After an update the first launch is often exactly such a relaunch - in a sample of 48 background launches, 38 were followed by another without the app ever being opened - so most people would never have seen the 2.2.0 changelog. `AppFeature` waits for both `appScreenLoaded` and `hasBeenActive`, the second fed by the root view's scene phase (delivered for the phase the view appears in, not only for changes), and `whatsNewDecided` makes it a single decision: a process that loads out of sight and is never opened records and presents nothing, and one opened later presents once, on that open. The decision is a pure step with no effect fan-out, which is what lets it be tested without standing up every launch dependency.
- **And never while the hard gate is held or up (§3.16): an owed sheet waits, unrecorded, and is decided a beat after the gate clears.** 3.0.0 made the clash reachable: an updater with no subscription and no running tank meets `launch_gate` on the very launch that owes them the changelog, with the paywall seated before any view exists. The cover is presented from the Tank tab's navigation stack and this sheet over the tabs, two presentations from two hosting controllers that nothing in the app orders. In the order a gate still held for StoreKit at the activation would produce - the sheet first and the paywall settling over it seconds later, since a Release build re-reads for about twelve seconds before deciding somebody does not pay - the sheet loses: measured with the cover's other collisions (§3.16), the cover went up and SwiftUI took the sheet down under it, writing `whatsNewPresented` back to `false`. The version is recorded in the step that asks for the sheet, so that is the update spent after a few seconds on screen. Asked for together, as a paywall seated before any view exists would be, which one shows was not measured, and holding the sheet means it never has to be. So `decideWhatsNew` asks `TankNavigationStackFeature.State.isHardGateHeldOrUp` after the hotfix question and, while it is true, decides nothing. It is asked again after every action, the way the tank's cheer and widget how-to are, so whichever action clears the gate - a purchase, a restore or a redeemed code taking the paywall down, StoreKit settling a held gate with no paywall, a restored running tank letting its owner past - starts a beat of `AppFeature.whatsNewAfterGateDelay` (1.5 s), after which the decision is taken if the gate is still clear and the app is in front. A beat, because the cover is still on its way down when its state clears, and a sheet asked for in that moment is the same collision the other way round; the widget how-to waits as long for the same reason. A reader the gate never lets past never has the release spent: it waits for a launch that does.
- **A fresh install is never interrupted.** `AppLaunch` records the current version before any screen exists, so `hasUnseenFeatureRelease` is already false by the time onboarding finishes - which matters because that moment already presents the guided paywall (§3.10), and a changelog on top of it would be a third modal in a row over a user who has missed nothing.
- **The sheet carries a close button; the pushed screen does not.** `WhatsNewView` itself has no dismissal chrome, because pushed from Settings it already has the system back chevron and a second exit beside that is the two-back-buttons trap. The sheet presenter supplies the `Button(role: .close)` instead, which is where the convention puts it. *(The reference designs split here - one uses a bottom "Continue", the other a corner close - and Pixfin's own sheets all use the corner, so consistency decided it.)*
- **Analytics:** `settings_whats_new_tapped` on the row, and `whats_new_auto_presented { from_version }` when the sheet opens itself - carried by a follow-up action rather than read off the action that took the decision (`appScreenAppeared`, an activation, or `whatsNewDue` at the end of the beat after the hard gate), because the analytics closure runs *before* the base reducer and so cannot yet know whether a sheet appeared. `from_version` is the update that earned the interruption; the version moved *to* is the build, which every event already carries. Nothing on the screen itself is tappable. **From 3.0.0 it counts no updater the gate held who did not then subscribe**, so read its rate against updaters who got past the gate rather than against every update.
- **v1.0 status - shipped.** Thirty-eight entries across eight releases (3.0.0, 2.3.0, 2.2.0, 2.1.1, 2.1.0, 2.0.1, 2.0.0, 1.0.0), localized to all nine languages, one of them illustrated. `uitest-seed-unseen-changelog` records a version below the whole catalog, which is how the e2e reaches the auto-present and the fastest way to look at either surface by hand. There is deliberately no e2e for a hotfix badging without presenting: the shipped catalog holds no two releases differing only in their patch number, so no recorded version can put the app in that state, and the rule is covered against synthetic versions instead. The hold behind the hard gate is reducer-tested only: the e2e suite launches premium by default, so the gate never stands in front of the auto-present there.

---

## 4. Monetization

### Hard paywall, three tiers, no free tier

**This reverses the model Pixfin launched on, so it is stated first.** The app sold
itself freemium - a genuinely usable free tier, with premium buying aesthetic
choice rather than function - and the analytics said what the category already
knew: it converted almost nobody. Premium is now the door. A user either
subscribes or does not see the app, and everything below describes what the three
tiers buy rather than what a free tier keeps.

Two things survive the reversal and are not negotiable:

- **A tank in flight is never repossessed.** An existing user with an unfinished
  tank is let past the gate with full access until that tank is done with. Pixfin
  has forbidden mid-tank abandonment since v1, and a paywall that took back a
  creature somebody was four days into raising is the punishment §5 principle 1
  rules out. The gate arrives at their next launch, or the moment they ask for
  another tank. See §3.16 and Stack's `PremiumGate`.
- **Still no ads, ever**, and no third-party tracking. That was never a
  free-tier concession - it is the family-safe 4+ posture (§5 principle 6), and it
  applies to a paying user exactly as it did to a free one.

What the reversal costs, and what it does not: the widget, the Apple Watch app and
iCloud sync are no longer "free forever" in the sense of §5 principle 2, because
there is no free tier for them to be free *in*. They are still unpaywalled
*within* the subscription - the benchmark rival charges extra for them and is
loudly resented for it in its own reviews - so the wedge that argument was built
on is intact, but the sentence it was written as is not.

### Two subscriptions, a special offer, no Lifetime

| Tier                       | Price       | Trial            | Type                       |
| -------------------------- | ----------- | ---------------- | -------------------------- |
| **Yearly** (default offer) | $44.99 / yr | 7-day free trial | Auto-renewing subscription |
| **Monthly**                | $9.99 / mo  | None             | Auto-renewing subscription |
| **Yearly, special offer**  | $22.99 / yr | 3-day free trial | Auto-renewing subscription |

The third is sold only on the special offer a cancel at Apple's sheet opens (§3.16), never on the prices page.

**Pricing rationale (3.0.0, a product call made with the prices page, §3.16):**
- **The two-card page is Brainrot's**, whose cards were A/B tested at length, and the prices go with it: the yearly plan's big figure is its month, **$3.75**, against Monthly's $9.99, so the yearly card reads as the deal it is - about 62% under twelve months of Monthly ($119.88).
- **7-day free trial on yearly** reduces commitment friction, as before.
- Still below Calm / Headspace ($69.99/yr) - Pixfin is a habit tracker, not therapeutic.
- **The launch prices were $29.99 / yr, $4.99 / mo and $79.99 Lifetime**, benchmarked dead-centre of a 10-app cozy / companion / habit cohort on 2026-06-30. The move up follows Brainrot rather than that cohort, and one yearly purchase is all the price history there was, so it is a bet to read against trial starts per install (§3.10), not a finding.
- **Existing subscribers**: whether they keep the price they bought at is App Store Connect's setting, chosen when the price is changed there.

**Apple fee math:** with the Small Business Program (under $1M/yr revenue → 15% fee):
- Yearly subscribers net **~$38.24** per year
- Monthly subscribers net **~$8.49**/month
- Special-offer subscribers net **~$19.54** per year

Switches to standard 30% only if/when annual revenue exceeds $1M.

### What premium unlocks (v1) - the same on either plan

- Premium themes: Tropical Reef + Deep Sea + Satoyama 里山 + Amazon River (free has Freshwater)
- Premium journeys: each premium theme includes its base journey (`tropical-reef-swim`, `deep-sea-descent`); future content drops add more journeys per theme as a paid-tier benefit without expanding the species catalog (per §3.8.1)
- Expanded species roster: **29 paid-tier species** across Tropical Reef, Deep Sea, Satoyama and Amazon — including the two longest lifecycles in the app (snowflake moray and Japanese giant salamander, 7 stages each) and the app's only echinoderm, the sea pig — versus 3 freshwater species in the free tier
- Unlimited gallery (free capped at 3 completed tanks)
- All five encyclopedias (Freshwater + Tropical Reef + Deep Sea + Satoyama + Amazon)
- **Every colour morph, on every tank, free** (§3.7.1) - a free user once paid $0.99 a tank for one; nobody pays now, because there is no free tier for the price to have described
- Advanced stats: the Progress tab (§3.19) - the plan, goals met, the activity calendar, personal bests and tank records

*(Premium decor was part of this set but is deferred with the decor feature — see §3.13 / §6 backlog.)*

*(The advanced-stats layer was originally specced as a deferred subscriber-only `InsightsView` (§6 v2 backlog item 6) but **shipped in v1.0** as per-card-gated content on the Stats screen, which became the Progress tab in 3.0.0 (§3.19). The per-tank breakdown also shipped — free — in the gallery entry (§3.9). Residual v2 bits: a tank-growth correlation chart and a 30-day window option.)*

### There is no free tier - what grace keeps instead

**Retired.** The list that stood here described a genuinely usable free tier: the
full walking mechanic, the Freshwater theme, the widget, HealthKit and the Watch,
iCloud sync, three kept creatures, the Freshwater encyclopedia. None of it is
reachable without a subscription now.

What replaces it is **grace**, which is narrower and temporary by design: an
existing user with an unfinished tank keeps **everything**, not a free subset,
until that tank is done with. That is the opposite shape to a free tier - it is
not a reduced product held open indefinitely, it is the whole product held open
for the length of one run. A user in grace can finish their creature, name it,
share it, browse every biome and read every encyclopedia; when the tank archives
they meet the gate at their next launch, or the moment they ask for another tank.

The free-tier levers went with it, and their code is gone too: the **3-creature
gallery cap** (§3.9), the **Freshwater-only encyclopedia** (§3.14), the **locked
biome cells** (§3.9) and the **locked Stats cards** (§3.19). For a while they
survived as what the app drew in the seconds on a fresh install before StoreKit had
answered; they were removed in 3.0.0, so nothing past the gate is locked for anyone.

### Lifetime is no longer sold

A one-time Lifetime tier ($79.99, `pixfin.lifetime`, a non-consumable) shipped from launch as an escape hatch for readers who reject subscriptions, and was retired in 3.0.0 with the price change, by product call: the prices page sells two plans (§3.16). **Nobody who bought it loses anything.** `SubscriptionPlan.lifetime` and the `.lifetime` entitlement stay, so a Lifetime buyer is premium for good and Restore keeps finding the purchase; that is also why the product is **removed from sale in App Store Connect, never deleted**. The paywall ignores a pick of it that got through anyway, and `plan: lifetime` on funnel rows before 3.0.0 keeps meaning what it meant.

### What we DON'T do
- ❌ Paywall the core mechanic — free tier must be genuinely usable
- ❌ Show ads of any kind, ever — no banners, no interstitials, no rewarded video, no "watch ad to unlock" mechanics. Pixfin is permanently ad-free for free and paid users.
- ❌ Embed third-party tracking SDKs (no AdMob, no IDFA access, no UMP, no ATT prompt)
- ❌ Stand between a subscriber and cancelling. The app has no cancel flow of its own to put in the way: a subscription is cancelled in Apple's own subscription settings, and the trial reminder names the last day that costs nothing (§3.16)
- ❌ Themed tank packs as separate IAPs - themes are included in either plan, simpler messaging, avoids the "Plant Nanny got greedy" trap

**There are no à-la-carte purchases at all. There was one, and it is retired.** The $0.99 colour morph (`pixfin.morph`, a consumable) was a deliberate exception to the blanket no above, and the reasoning is kept because it is the shape any future exception would have to take:

- **Its job was creating payers, not revenue.** Net was ~$0.84. The paywall's only ask was then $29.99/yr, $4.99/mo or $79.99 lifetime, and the argument was the spread alone - a $0.99 ask below a $29.99 one - judged on whether buyers subscribed **more** than matched non-buyers rather than on what it took.
- **It was not a theme pack.** One recoloured creature for one tank, chosen before payment and frozen into the archived record. Themes, journeys, species access and the gallery cap were subscription-only throughout; nothing that gates *content* was ever sold à la carte.
- **Why it went.** The price existed to separate a free user from a subscriber, and the hard paywall (§3.16) removed the free tier. The only person it could still reach was somebody inside their grace - a user the app has already decided owes nothing until their current tank ends - which is the opposite of the cohort it was aimed at. **It also never produced a single sale**: no Buy tap was recorded in the app's whole history, so the rung was never evidence for or against itself.
- **The one thing that must stay true is the direction of the pitch.** Morphs justify the subscription; the subscription is never justified by morphs. Do not let the creature roster (§3.16's wall of creatures) become "and recolours too" - the collection loop is the moat, and a cosmetic riding on it would dilute the one thing no rival can copy. **That rule fixes where a morph row may sit** should one come back: below species and biomes, which is as high as it may go. Promoting it past those two is the edit this bullet exists to refuse.
- **Not a rarity economy** - still the rule, and now the only rule left governing morphs. Real names only (Shubunkin, Sarasa, Tancho, Black Moor, Bubble Eye, Marble, Cambodian, Nemo, Butterfly, Mustard Gas, Tuxedo, Albino, Red Koi, Japan Blue, Half Black Red), no tiers, no stars, no "Legendary", chosen rather than rolled. A rarity tier is the first brick of the gacha economy §1 names as the anti-pattern.
- **Rejected alongside it, and still rejected: a progression boost** that shaves the step requirement. It sells the thing retention runs on, and it makes the completed-tank stats grid and share card report numbers that are not true.
- ❌ **A weekly tier.** Validated against the 2026-06-30 benchmark: a weekly impulse sub ($3.99–$7.99/wk) appears **only** in the churny AI-pet / consumable-currency cohort — every cozy leader Pixfin models (the $1.01M/mo companion leader, the benchmark rival, the water-aquarium incumbent) is annual-led with no weekly. Weekly belongs to the friction model Pixfin inverts, so its omission is deliberate, not an oversight.
- **An exit discount: reversed in 3.0.0, by product call.** This line said no: no *"We have a gift!"* screen after a cancelled purchase, and no discounted plan behind it, citing the reference app's *"83% OFF"*, whose struck €34.99 → €22.99 is 34% off while the 83% holds only against twelve months of its monthly price. Pixfin now has one, the special offer (§3.16), and keeps the honest half of that objection: its percentage and its struck price describe the same comparison, both against the monthly plan, and nothing on it claims to be one-time.

---

## 5. Universal design principles (cross-app pattern)

These are the **non-negotiable** principles distilled from 80 reviews across the two reference apps (SG + WA):

1. **Never punish the user.** Missed days lose nothing. No "your plant died" guilt loops. (WA: "no repercussions when you don't meet your goal" was a top 5★ theme.)
2. **Free tier must work.** All metrics, all sync, all core features. Premium unlocks aesthetic choice, not function.
3. **Widget is the product.** Most engagement happens passively. Optimize for "glanceable joy."
4. **Animation quality is differentiation.** Both reference apps fail here — modern animation easily beats them.
5. **Notifications must earn attention.** Bloom events only. No streak nags, no shame messaging.
6. **Family-safe by default.** No ads ever, no third-party tracking, content rating 4+, no dark patterns.
7. **Multi-device is table stakes.** iCloud sync free tier.
8. **TikTok-shareability is a design constraint.** Every milestone moment must look good in a 5-second screen recording.

---

## 6. Roadmap (v1.0 → v1.1 → v1.2 → v2 backlog)

### Planned releases (already specced — phased per §1)

| Release | Headline feature | Marketing hook |
|---|---|---|
| **v1.0** (launch) | Steps + water dual-metric tank *(water retired 2026-09; steps only since)* | *"Walk + drink water → grow your aquarium"* |
| **v1.1** (~2 months post-launch) | Sleep duration → tank lighting cycles + nocturnal creatures | *"Pixfin just learned to dream — your sleep now lights the tank"* |
| **v1.2** (~4 months post-launch) | Mindful minutes → rare jellyfish + slow-bloom anemones | *"Calm minutes hatch rare jellyfish in your reef"* |

Each post-launch release pairs the new metric with:
- An in-app permission prompt for the new HealthKit data type (sleep / mindful) on the first launch after update.
- A push notification to existing users announcing the new metric ("Pixfin learned a new trick").
- An App Store update screenshot + version notes showing the new growth element.
- A TikTok/Instagram demo clip showing the new mechanic in action.

**Why the phasing is the marketing plan**, not just the engineering plan: each metric ship becomes a re-engagement event for the v1.0 cohort and a fresh App Store discovery moment. Launching with all four at once burns the "what's new" lever in a single shot. See §1 *Metric phasing* for the full rationale.

### Deferred from v1.0 (specced, pulled, schema retained)

- **[Strong] Tank decor** — the full decor feature (catalog, drag-to-place, premium/earnable items, soft-revoke) was specced for v1.0 but **cut to keep the launch surface tight**: the home tank scene is small and creature-dominated, leaving little room for per-item decor to read well. The persisted slot is retained empty so re-adding it needs no migration — `Tank.decorPlacements` / `GalleryRecord.decorPlacements` stay as `[DecorPlacement]` (always `[]`), and the `DecorPlacement` model ships now. There is no `DecorStoreFeature` in v1.0. Full preserved design + rationale live in §3.13; the related surfaces this removed (the decor quick-stat pill in §3.15, the paywall decor tile + copy in §3.16, premium/free decor unlock bullets in §4) all note the deferral. Reconsider once the tank scene gets a larger surface (e.g. a tap-to-expand full-screen tank) where drag-to-place has room. *2026-06-29 review refresh re-validated the [Strong] tag:* an explicit WA request (freq 3, "a little store from points earned and you can add decorations to the tank") plus the steps-garden precedent's praised custom pots + "show the special pot settings on share" asks — among the strongest-evidenced deferred items, not speculative.

### v2 backlog (unplanned, evidence-tagged)

Features deferred from v1.x, labeled by **evidence strength** from the research:

- **[Strong]** — multiple direct review requests, or one explicit detailed request
- **[Medium]** — single explicit review request
- **[Weak]** — vague single mention
- **[Inference]** — no review evidence; synthesis from adjacent themes or iOS best practice

Ordered by evidence strength, then estimated value:

1. **[Medium] Friend gardens / shared tanks** — *promoted [Weak]→[Medium] on the 2026-06-29 review refresh:* this is **the steps-garden precedent's single most-requested feature** (freq 15 / 200 JP reviews — e.g. "I wish I could connect with friends and share how much we've each grown"). **The same refresh surfaced an explicit counter-signal**, though — multiple 5★ reviewers beg the steps-garden precedent to *stay simple* ("please don't add friends/items, the calm is the point"), so the deferral instinct is *confirmed, not reversed*: if it ships it must be opt-in and kept out of the calm core loop. Still requires a remote DB (see Stack §5 — CloudKit Public DB or Supabase). (Earlier 2026-04-25 signal: SG 1 vague review; WA zero social requests.) **Defer until the demand can be reconciled with the keep-it-simple cohort.**

2. **[Medium] Carryover / overflow progression** — surplus metrics from a completed tank roll into the next tank instead of being lost. *Promoted [Weak]→[Medium] on the 2026-06-29 review refresh:* the steps-garden precedent's forgotten-seed / capped-overflow waste is a recurring frustration ("carryover caps at 10k and the rest is discarded — and I keep forgetting to re-plant"), on top of the original appreciation signal (SG 5★ 音子ちゃんフレンズ: "grow over goal carries to next plant — appreciation"). Small retention lift, low engineering effort, candidate for a fast post-launch update.

3. **[Weak] Toggle ambient effects** — Settings switch to hide background sparkles and light effects so the plant/fish stands alone for purist users. SG 5★ (E D A): "Wish to hide environmental effects so I can see the plant alone." Aesthetic preference, low impact.

4. **[Inference] Streak insurance** (no shame, freeze streaks during sick days) — no reviewer requested this directly. Inferred from WA "no punishment when you miss a day" being a recurring 5★ positive theme; extends the principle to streaks.

5. **[Inference] Apple Health "trends" widget** (weekly habit pattern overlaid on tank growth) — no review evidence. My synthesis; could be a strong engagement loop, but unvalidated.

6. **[Inference] Advanced insights - MOSTLY SHIPPED.** What was specced here as a deferred subscriber-only `InsightsView` landed in v1.0 as premium cards on the Stats screen, and has lived on the **Progress tab** since 3.0.0 (§3.19): the activity-calendar month heatmap, personal records (best day/week/month, in Personal bests), and tank records (fastest tank, most creatures in a month, biggest tank, most-raised species). The per-tank breakdown (days to complete, peak day, daily-effort distribution) also shipped - **free**, in the gallery entry (§3.9), frozen onto `GalleryRecord.dailyEffort` at archival. **Residual backlog** (genuinely still deferred): the tank-growth correlation chart (creature growth-stage line overlaid on the step bars across a tank's lifecycle), a 30-day chart alongside Your steps' weeks, and a day-of-week (rather than calendar-month) heatmap. There is no separate "Insights" screen - the cards live on the Progress tab, with no locks since the hard paywall (§3.16).

7. **[Inference] Personality archetype system** — originally proposed as a subscriber-only behavioral flavor system (Curious / Calm / Bold / Shy / Drifting) with subtle effects on creature movement and reaction animations, plus a personality picker in the next-tank flow and a corner badge in the gallery. **Deferred from v1.0** — adds engineering surface (per-archetype animation tuning, picker UI, gallery badge layout) and content surface (per-species archetype availability table) for marginal value over the naming + species-roster levers already shipping in §3.12 + §3.7.1. Reconsider only if post-launch reviews ask for it. The original §3.7.1 archetype availability table is intentionally not preserved here — should the system return, re-derive availability from biology fresh.

8. **[Inference] Monthly seasonal decor drops + early-access tiering** — premium decor catalog refreshes each month with new themed packs (e.g., October haunted shipwreck, December winter ice geode, summer kelp forest). Yearly subscribers see new drops first (e.g., 14 days before Monthly subscribers); the §3.15 "Days remaining in this seasonal pack" pill becomes a gentle scarcity nudge while a drop is in its limited-time window. **Deferred from v1.0** because (a) it requires either monthly App Store releases or a date-gated bundled catalog (~12 months of art shipped at launch), (b) it requires sustained content production cadence we haven't committed to, and (c) the "Monthly subscriber feels demoted" risk if Yearly users get new content first conflicts with §5 principle 1. Reconsider in v1.1+ once content production cadence is proven and we can decide whether early-access tiering is worth the Monthly-tier UX cost. **Depends on the base decor feature shipping first** — decor itself is deferred from v1.0 (see "Deferred from v1.0" above).

### 2026-06-29 review-refresh additions

New candidates and design cautions from the 2026-06-29 Apple-RSS review refresh (200 SG (JP) + 117 WA (US) reviews — see §8). These extend the ordered list above; they are dated separately rather than renumbered into it.

9. **[Medium] Living-aquarium view** — an optional, read-only scene showing *all* of the user's collected creatures swimming together, beyond the per-tank star + Pokédex grid. WA freq 2 ("please upgrade to show all the fish"). Compatible with one-creature-per-tank (a gallery payoff, not a mechanic change); a strong TikTok-shareable surface and a natural subscriber surface that compounds past the free-3 cap.
10. **[Medium] Light creature-care interaction** — tap-to-feed / play that triggers a reaction animation, with **no hunger meter and no failure state**. WA freq 3 ("feeding the fish and earning some plants"). Must stay additive-delight-only to honor §5 principle 1 (*never punish*) + family-safe — never "feed or the creature suffers."
11. **[Medium] Growth-record timeline - SHIPPED in 3.0.0** as the Progress tab's Your companion card (§3.19): the running creature's stages, each dated the day it was reached. SG freq 2 ("a friend can't tell how far I've come without seeing earlier stages"); pairs with the share funnel.

**Design cautions (live in their home sections):**
- **Effort-payoff proportionality** (§3.7.1 ramp) — the steps-garden precedent's high-step seeds draw a "walked 90,000 steps and got a tree that won't even bloom — so disappointing" backlash. Keep the terminal creature at the 60k steady-state target always reading as a *satisfying* bloom, never an anticlimax; the payoff must visibly scale with the effort the ramp demands.
- **Preserve some surprise** (§3.7.1 species picker) — the steps-garden precedent's RNG "what will bloom?" mystery is a top-5 engagement driver (~23 reviews); Pixfin's deliberate user-picks-species flow trades it away, so keep *some* reveal alive via the journey/environment shift and the stage-transition anticipation.

**QA follow-ups (not features):**
- Verify background-reminder reliability — WA freq 2, "they just stop sending reminders."
- Contrast-audit the tank / Progress tab number styling against the §3.11 accessibility baseline — WA "with declining eyesight I'd love for the numbers to be darker."

**Stewardship rule:** before promoting any [Weak] or [Inference] item to an actual sprint, validate with TestFlight beta users or run fresh review mining on Pixfin's own reviews once launched. (Note: the third-party review endpoint used for the early sweeps was non-functional as of 2026-06-29 — the working path is Apple's public RSS customer-reviews feed: `itunes.apple.com/<cc>/rss/customerreviews/page=N/id=<storeId>/sortby=mostrecent/json`.) Don't build features on assumed demand.

---

## 7. Out-of-scope for v1

To keep scope honest, these are explicit non-goals:

- Android version — iOS-first, not iOS-only forever, but not v1
- Multiplayer / real-time features
- AR tank viewing
- Custom fish design (users drawing their own creature art)
- Integration with non-Apple wearables (Garmin, Fitbit, etc.)
- Gym/workout tracking beyond what HealthKit gives us natively

---

## 8. Source attribution

Every feature in this spec traces back to one of:

- **Steps-garden-precedent review mining** — 30 JP reviews via a third-party review endpoint (2026-04-25 session)
- **Water-aquarium-incumbent review mining** — 50 US reviews via a third-party review endpoint (2026-04-25 session)
- **Keyword difficulty research** — US + GB markets, 10 keywords each (2026-04-25 session)
- **Category exploration** — Health & Fitness, Lifestyle, Productivity, Sports, Utilities (2026-04-25 session)
- **ASO + competitor refresh** — keyword-difficulty sweep (20 terms × US + GB) + store-listing teardowns of the two reference apps (2026-06-29 session); feeds the App Store metadata in `fastlane/metadata/` + the §1 competitive framing
- **Competitor review refresh** — 200 steps-garden-precedent (JP) + 117 water-aquarium-incumbent (US) reviews via Apple's public RSS customer-reviews feed (2026-06-29 session); the third-party review endpoint was non-functional, RSS used as the fallback. Feeds the §6 strengthenings (items 1, 2) + the 2026-06-29 additions (items 9–11) + the design cautions
- **Competitive + market-intel sweep** — app-discovery pass (24 apps across 5 tiers) + store-listing deep-dives on 8 competitors + a game/cozy keyword-difficulty sweep (US + GB) + an ad-library audit (2026-06-30 session); surfaced **the steps + water tracker** as the key benchmark rival, confirmed the three-pillar intersection is unclaimed, and produced the game/cozy keyword finds. Feeds the §1 competitive framing + the App Store metadata in `fastlane/metadata/`.
- **UA audit + cozy-leader teardown + cross-market keywords** — ad-library scan on the benchmark rival, the steps-creature gacha app and the idle-aquarium incumbent (all zero indexed paid ads), store-listing teardowns of the two cozy-companion leaders, and keyword difficulty across **CA · AU · IE** (6 proven terms each) plus 3 new US cozy/game terms, and a **~200-review Apple-RSS mining of the benchmark rival** (its design-praise / paywalled-widget-resentment / creature-gap-demand themes + an inferred growth curve, since download/revenue historicals were not available) — all 2026-06-30 follow-up session. Confirms the lane is won organically by every scaling player, surfaces the free-widget/free-watch wedge, and feeds the §1 UA + teardown + benchmark-rival-review framing, the cross-market keyword matrix, and the share-artifact funnel above.
- **New-entrant scan** — an app-discovery pass over 2026 releases across the aquarium / step-creature / steps+water lanes (sorted by growth) + a store-listing profile of the closest steps+aquarium convergence (2026-06-30 follow-up). Confirms the 2026 aquarium flood is hobbyist tank-trackers, the "steps → creature" micro-category is exploding but steps-only / no-aquarium, and that closest convergence is a punishment-based, stalled solo project — the three-pillar moat is intact. Feeds the §1 new-entrant framing.
- **Companion-forward keyword check** — keyword difficulty on *aquarium pet*, *widget pet*, *virtual pet*, *fish pet*, *self care pet* (US + GB, 2026-06-30 follow-up), testing whether a creature-led title can rank instead of the metric-led one. Found *aquarium pet* (27/20 US) and *widget pet* (35/25 US) reachable and on-brand, *virtual pet* mega-franchise-walled, *self care pet* an off-genre trap — and surfaced the missing `widget` keyword token. Feeds the App Store title/keyword decisions.
- **Marketing creative + competitive watch** — app-discovery + ad-library + store-listing sweep (2026-06-30 follow-up) → the ad-creative hook bank, the benchmark-rival store/pricing/growth teardown and the companion-advertising-wave scan — all since retired from the marketing doc.
- **Monetization intelligence** — store-listing teardown (IAP ladders + gated-feature lists + revenue/downloads) across a 10-app cozy/companion/habit cohort + ad and paywall conversion-copy mining (2026-06-30 follow-up). Produced the pricing/tier benchmark, the revenue-per-download leaderboard, and the premium-feature value-ladder → the Features §3.16 paywall reorder and the Features §4 no-weekly-tier decision. *(The standalone monetization write-up has since been retired from the marketing doc; the decisions it drove live in Features §3.16 and §4.)*
- **Creator-outreach sweep — RETIRED 2026-07-17, findings withdrawn.** A third-party creator/organic-content roster across 8 comparable apps in the cozy / companion / habit cohort, 2026-07-01. It claimed to validate 13/15 hand-built handles and set a sourcing rule; review found the resulting handles unusable, so **the roster, the ~8 net-new targets, and the sourcing rule are all withdrawn** — see Marketing repo §1. What the sweep actually measured was adjacency to comparable apps, not whether a creator is worth contacting. Retained only as a negative result: adjacency-derived rosters are not a usable outreach source for Pixfin.
- **TikTok creator sourcing (TopYappers)** — `search_creators` (free) → `get_creator_profiles` (1 credit) → `search_videos` (1 credit) over the cozy-gaming / life-sim / virtual-pet niches, 2026-07-25. Kept 4 of 94 candidates and sent the same day, for ~84 credits of 30,000. Supersedes the retired adjacency-based creator-sourcing method. Server is **read-only** (14 search/list tools, no send — sending is the web app's Outreach Agent), and its demographic fields are unusable. Full method, dead niches, and gotchas in Marketing repo §1.

This document should be updated as new research lands or assumptions get tested in TestFlight beta.


---

# Part II: Stack

> Architecture: **The Composable Architecture (TCA)** by Point-Free.
> All feature decisions in `Features` are implemented through this stack.

---

## 1. Platform baseline

| | |
|---|---|
| **Minimum iOS** | 26.0 (strictly enforced — required for Liquid Glass) |
| **Minimum watchOS** | 26.0 (aligned with iOS) |
| **Devices** | Universal — iPhone + iPad both shipping in v1 |
| **Swift** | 6+ (strict concurrency on by default) |
| **Xcode** | 26+ |
| **Dependency manager** | Swift Package Manager only |
| **Build config** | Two `xcconfig` files: `Debug` (dev bundle ID, `.dev` App Group, side-by-side installable, StoreKit Sandbox) and `Release` (used unchanged for TestFlight and App Store). No staging config — there is no backend, no CloudKit Public DB, and no sharing/social surface ever planned, so nothing to stage. Release archiving, the build-number bump, and TestFlight upload are automated via a fastlane lane (§16). |

We accept the audience trade-off of an iOS 26 floor in exchange for design fidelity. Liquid Glass is a non-negotiable requirement — the entire UI assumes it. No fallback chrome for older iOS versions, no `if #available` branches around glass surfaces.

---

## 2. Architecture — TCA

The entire app is organized as a tree of TCA reducers. No MVVM, no controllers — every feature is a `Reducer`, `State`, `Action` triple.

### 2.1 Why TCA for Pixfin
- **Testability** — `TestStore` covers reducer logic deterministically without UI. Critical for HealthKit + IAP flows where manual testing is painful.
- **Composition** — phone, watch, and widget targets all consume the same feature reducers. Write once, mount in three contexts.
- **Effect management** — HealthKit background delivery, StoreKit transactions, push notifications all flow through `Effect` and `@Dependency`, so they're swappable in tests.
- **Shared state** - `@Shared` property wrapper makes user data (tank state, gallery, settings) trivially synchronized between the iOS app and its widget (a shared App Group container on the same device). The **watch is a separate device** - App Group containers don't reach it - so it syncs over `WatchConnectivity` instead (§2.5).

### 2.2 Feature tree (planned)

```
AppFeature (root)
├── TankFeature                  // main aquarium scene
│   ├── CreatureSimulationFeature  // SpriteKit bridge state for the central creature (fish, octopus, jellyfish, seahorse, etc.)
│   ├── ProgressionFeature         // steps → growth rules (v1.1: + sleep; v1.2: + mindful, if specced so)
│   └── CreatureDetailFeature      // tap-the-creature sheet: name, species, "did you know?"
├── WalkRemindersFeature         // walk reminder schedule
├── HealthSyncFeature            // HealthKit read/write coordinator
├── GalleryFeature               // creature-roster collection (one matured creature — fish or non-fish — per archived tank)
├── ThemePickerFeature           // tank theme picker (subscriber-gated for premium themes); also `SpeciesPickerFeature` + `CreatureNamingFeature` for the new-tank flow's later steps
├── EncyclopediaFeature          // browsable species reference (educational layer)
├── ProgressFeature              // the Progress tab - goals met, the plan, your companion, your steps, changes, activity level, activity calendar, personal bests, tank records
├── SettingsFeature              // permissions, units, notifications
├── OnboardingFeature            // permission sequence
└── PaywallFeature               // subscription purchase + restore
```

Each top-level reducer is its own SPM target under `Sources/` (see §4). The reducer type keeps the `*Feature` suffix (e.g. `TankFeature`); the folder and SPM target it lives in drop the suffix (e.g. `Sources/Tank/`, target name `Tank`). Sub-features (`CreatureSimulationFeature`, `ProgressionFeature`, `CreatureDetailFeature`) live inside their parent feature's folder.

### 2.3 Shared state (`@Shared`)

These slices live in `@Shared` and are read directly by the iOS app and its widget (same-device App Group). The watch can't reach them across the device boundary — it receives a projection over `WatchConnectivity` instead (§2.5):

| Key | Type | Persistence |
|---|---|---|
| `currentTank` | `Tank` | `.fileStorage` (App Group) |
| `userSettings` | `UserSettings` | `.appStorage` |
| `iapEntitlements` | `Entitlement` | `.fileStorage` (App Group) — `Entitlement` is a Codable struct, so appStorage doesn't fit. Written **only** by `SubscriptionService` implementations (purchase / restore / launch reconcile / `Transaction.updates`); the hard paywall's gate, Settings and analytics read it, and nothing past the gate locks on it. |
| `onboardingProfile` | `OnboardingProfile` | `.fileStorage` (App Group), declared once for both configurations and never CloudKit-mirrored: it records one install's run through the onboarding tour, not progress. Each of the tour's question pages writes its own field on Continue, the later pages, the plan and the paywall read it, and every field is `nil` until its question is asked. |
| `planStartedOn` | `DayKey?` | `.fileStorage` (App Group), CloudKit-mirrored in RELEASE (§5.2.1). The day the reader's walking plan started, which the Progress tab measures the plan from. `AppFeature` seats today once the launch restore has answered without one - never before, or a reinstall's own start could not come back - and nothing overwrites it. **A day, never a number**: the plan's goal on that day is worked out again from Health (`WalkPlanHistory`). |
| `dailyWalk` | `DailyWalk?` | `.fileStorage` (App Group), declared once for both configurations and never CloudKit-mirrored: a walk is read from the steps of the device that shows it. Today's walk as the tank last read it (Features §3.7.3). The tank is its only writer - a read that moves it, a denial that clears it - and `WatchSyncFeature` carries it to the glance surfaces in the snapshot (§2.5). |

**Nothing past the gate reads the entitlement to lock anything.** `PremiumGate`
(`Models`) holds the gate's policy - `hasRunningTank` (grace: an unfinished tank is
let past to be finished) and `allowsNewTank` (starting a tank is a premium act) -
and `TankNavigationStackFeature.State.evaluateHardGate` applies it, in one place.
The invariant it keeps is **anyone who can see the app has everything**, so no
surface renders a lock and no feature needs to know how a user got past.
**Analytics reads the raw entitlement**, because `is_premium` on an event means the
standing tier. A grace flag (`premiumGrace`) once recorded the let-past for the lock
sites to read; it went with them in 3.0.0.

App Group identifier: `group.app.rjlabs.pixfin` — shared by the iOS app and its widget. **The watch cannot read this container** (App Groups don't cross the phone⇄watch boundary); it gets its data via `WatchConnectivity` (§2.5). The watch app and *its own* complication share a separate App Group on the watch.

**Per-build-config strategy.** The table shows the *conceptual* persistence; the concrete `SharedKey` differs by build configuration (Conventions §8.1). DEBUG persists locally (App Group `.dev` container; `galleryRecords` is in-memory + launch-seeded), RELEASE adds a CloudKit mirror to the irreplaceable slices (§5.2). Key ids and data shapes are identical across configs, so call sites are agnostic.

### 2.4 Dependencies (`@DependencyClient`)

Every side effect is a `@DependencyClient` so it can be swapped in tests.

```
HealthKitClient        // reads steps - nothing else, and nothing is written. v1.1: + reads sleep. v1.2: + reads mindful minutes.
NotificationsClient    // schedules milestone alerts
StoreKitClient         // subscription transactions, entitlement checks
CloudSyncService        // CloudKit sync coordinator
HapticsClient          // milestone celebrations
AmbientAudioService    // per-journey ambient soundscape (AVAudioEngine, gapless loop) — in the AudioServices target, NOT AppDependencies
SoundEffectService     // creature reaction / stage-up one-shots — also in AudioServices
AnalyticsClient        // privacy-respecting events
WidgetInfoService      // reads WidgetCenter.getCurrentConfigurations for widget-adoption analytics (§7)
MailComposeService     // wraps MFMailComposeViewController for in-app feedback (Features §3.20); falls back to a mailto: link
ApplicationStateService // reads UIApplication.applicationState live - the analytics background-delivery gate (§11) is its one consumer
ProtectedDataService   // protectedDataDidBecomeAvailableNotification as a stream - HealthSync asks for steps access again on unlock after a locked-store read (Features §3.3)
```

`WatchSyncService` (§2.5) and the by-id snapshot stores `WatchSnapshotStore` / `WidgetSnapshotStore` (§7) round out the App-Group/WCSession surface; the latter two are plain static stores, not `@Dependency` clients. Not every `@Dependency` is a side-effect client: `AppInfo` is a pure value provider — app version + OS + a friendly-mapped device model + locale — feeding the in-app feedback diagnostics footer (Features §3.20).

The `HealthKitClient` protocol surface stays stable across the phasing — v1.0 ships it with `requestAuthorization(for: [Steps, WaterIntake])`, and v1.1 / v1.2 extend the requested types in-place. Sleep + mindful permission requests fire from an in-app prompt when that metric's feature first surfaces (per Features §3.10), not from onboarding (which stays at the v1.0 two-permission shape) and not from `HealthSyncFeature`'s launch coordinator — its `.start` only probes already-decided access and never presents a sheet (Features §3.3).

All live under `AppDependencies/` with `Live`, `Preview`, and `Test` implementations colocated per file — except the audio services (`AmbientAudioService`, `SoundEffectService`), which live in the leaf `AudioServices` target alongside their bundled loops so the watch / widget / complication (which link `AppDependencies` but never play audio) don't carry them.

**`HealthKitService.swift` is `#if os(iOS)`-guarded, and the guard is an upload requirement rather than a tidiness one.** Every target that links `AppDependencies` links the whole of it, so the watch app compiled in a HealthKit reference it can never use — the phone is the source of truth and the wrist renders a synced snapshot (§2.5), so the watch holds no HealthKit entitlement and can never present the permission sheet. **App Store validation rejects the upload for that anyway** (ITMS-90683), because the check fires on a bundle's binary *referencing* the API rather than on the entitlement or on runtime behaviour, and it demands `NSHealthShareUsageDescription` + `NSHealthUpdateUsageDescription` on any bundle that does. Measured on build 2.0.0(2): the linker dead-strips the reference out of the iOS widget, which validated clean, and **does not** strip it out of the watch app, which failed. That measurement predates `DEAD_CODE_STRIPPING = YES`, which `Shared.xcconfig` now sets for every target, so it may no longer describe what either binary keeps. **The guard does not depend on it.** Whether code a target never calls survives stripping depends on what else points at it: Swift keeps its protocol conformance records through stripping, and each record keeps the code it points at alive. An upload should not pass or fail on what the linker happens to drop. Guarding the file compiles it out of watchOS entirely and costs the watch nothing — nothing in `WatchUI` or `WatchComplications` names `healthKitService`. **The guard must be `#if os(iOS)`, never `#if canImport(HealthKit)`** — HealthKit *is* available on watchOS, so the capability check compiles the file straight back into the watch, the identical trap `ParticleEmitterFactory` records for SpriteKit (§3.1.1). The alternative fix — re-adding the two usage strings to the watch target — ships a permission prompt for a sheet that cannot exist, which is what moving them onto the app target set out to remove; **the two strings are deliberately app-target-only** (`App/Configs/{Debug,Release}.xcconfig`) and must not go back into `Shared.xcconfig`, which the widget and watch configs both `#include`.

### 2.5 Watch ↔ phone connectivity (`WatchConnectivity`)

App Group containers do **not** cross the phone⇄watch device boundary, so the watch can't read the `@Shared` slices above — it mirrors them over a live link. The watch is therefore a **remote control + glance**, and the **phone is the source of truth**.

- **`WatchSyncService`** (`AppDependencies`, both devices) wraps `WCSession`. Phone→watch is `updateApplicationContext` (latest-wins, battery-friendly, survives backgrounding). Watch→phone is `sendMessage` when reachable, falling back to `transferUserInfo` (a queued, guaranteed-delivery transfer) when not. It exposes an `events()` `AsyncStream` and is `#if canImport(WatchConnectivity)`-guarded so non-watch builds still compile.
- **`WatchTankSnapshot`** (`Models`) is the phone→watch contract - and the iOS widget's view-model too (§7). It **embeds the `Tank`** plus the phone-computed counters the glance surfaces can't derive themselves, and both surfaces compute the steps bar and the growth stage through the same pure `ProgressionBudgets` rules the phone uses - no duplicated progression logic. The per-tank step count rides along as `currentLifetimeSteps`; other phone-computed fields are `dayNumber`, today's walk (`dailyWalk`) and the gallery/days counts. Built once via the shared `WatchTankSnapshot.make` factory, which projects the walk onto the day it builds for: none without a running tank, and past midnight no steps yet against the last goal read. The walk is optional on the wire, so a snapshot from an older build reads with none. **Two retired keys were removed from the wire**, and removing a key is safe where renaming one is not: the decoder never required them, so a snapshot cached by an older build still reads and one written now simply carries neither.
- **`WatchSyncFeature`** (`AppRoot`, phone-only, no UI - mounted by `AppFeature` like `HealthSyncFeature`) observes every synced `@Shared` slice and, on any change, **fans a fresh snapshot to both glance surfaces** from one place (`distribute`): the watch (over `WCSession`) and the iOS home-screen widget (cache to the App Group file `WidgetSnapshotStore`, then `WidgetCenter.reloadAllTimelines()`, §7). It **re-pushes on `reachabilityChanged`** (which fires when the session activates): the launch push can otherwise race `WCSession` activation and be dropped, and that re-push is what lets a relaunched phone resync the wrist instead of stranding it on a stale tank. The wrist sends only sprite requests back.
- **`WatchAppFeature`** (`WatchUI`) drives the watch app, which is a glance: it loads the cached snapshot, takes fresher ones as they land, draws them carried onto its own clock (read when the app becomes active and at each midnight while it is open), buzzes for a stage, a completion or today's ring closing from snapshot transitions, and asks for the creature sprite it is missing.
- **Creature art crosses the link as a file, because it cannot cross as a bundle.** The watch app and its complication do not link `CreatureArt` at all — one compiled copy of the catalog is 93MB against a 75MB ceiling for a watchOS variant, so no amount of deduplication would let the wrist carry it (Stack §5.3.1). `WatchSyncService.pushSprite(_:key:)` sends the single PNG for the active tank's species *and current growth stage* over `transferFile`, keyed by `CreatureSpriteKey` (`"<species.id>-<stage.id>"`, the same string `assetName(.stage(_:))` builds). The watch stores it in `CreatureSpriteCache` — an App Group slot beside the snapshot, so the complication can read it without the watch app running — and `TankGlancePage` draws it.
  - **It is not part of the snapshot, deliberately.** Snapshots push on every step delivery; a sprite only changes on a stage advance or a new tank. `CreatureSpriteOutbox` records the last key actually transferred, in the App Group so the answer survives relaunch, and `WatchSyncFeature` sends only on a change. `updateApplicationContext` could not carry one anyway - that payload caps around 262KB.
  - **The transferred copy is downscaled to ~400px by `CreatureSpriteTransfer`, and nothing in the catalog changes.** `TankGlancePage` constrains the creature's *height* to 54pt and leaves its width free, so the 29 stage sprites wider than 3.61:1 are drawn across the full ~205pt glance — at scale 2 that is ~410px, not the ~110px a height-bound creature needs. The source art runs 1024–2132px and 0.3–2MB. `transferFile` is opportunistic and gets deprioritised when the watch is on battery or out of range, so sending the full asset leaves the wrist on `symbolPlaceholder` for minutes to render something it cannot resolve anyway. This is a **transport encoding**: every iOS surface still draws the full-resolution asset and no file in `Assets.xcassets` is touched. (`CreatureSpriteTransfer` is `#if os(iOS)`-guarded because `UIGraphicsImageRenderer` does not exist on watchOS even though UIKit imports there — the same trap `ParticleEmitterFactory` records.)
  - **The watch can ask, because the phone cannot tell.** `CreatureSpriteOutbox` records what was *sent*, never what arrived, so a watch reinstall, a cleared container or a transfer that silently failed would leave the phone convinced the art is already on the wrist — and the placeholder would stand until the next stage advance, days away on a steady-state tank. `WatchAppFeature` therefore asks (`WatchSyncService.requestSprite(key:)`) whenever the sprite its snapshot calls for is not cached, once per key, retried when reachability returns. The phone answers by clearing the outbox marker and re-distributing; **it ignores the requested key** and sends whatever the *current* snapshot calls for, so a request for a stage that has since advanced never ships stale art.
  - **A stale cache renders as the placeholder, never as the wrong creature.** `CreatureSpriteCache.image(for:)` returns the sprite only when the cached key matches the one asked for, so in the window between a stage advance and its transfer landing the glance shows `symbolPlaceholder` rather than confidently drawing the previous stage. The key also lives in `WatchAppFeature.State`, because a file on disk is invisible to SwiftUI and that state read is what re-renders the glance the moment a sprite arrives.
  - **A failed transfer clears the outbox marker**, so the next gameplay change retries rather than leaving the wrist on a placeholder until the next stage advance.
- **Complication reads.** `WatchSnapshotStore` persists each received snapshot to the watch's own App Group file, so the WidgetKit complication (`WatchComplications`) renders the latest state even when the watch app isn't running; `WidgetCenter.reloadAllTimelines()` is kicked on each delivery.

> **Testing caveat.** `WCSession` only fully exercises on **real paired devices**. DEBUG builds use in-memory mocks + the `.dev` App Group, so cross-device sync isn't observable in the simulator.

---

## 3. UI layer

| Use case | Framework |
|---|---|
| App chrome (lists, settings, forms) | SwiftUI with Liquid Glass materials |
| Tank scene (animated marine creature, water) | SpriteKit, embedded via `SpriteView` under Liquid Glass chrome |
| Ambient soundscape (per-journey audio loop) | AVFoundation — `AVAudioEngine` + `AVAudioPlayerNode` (gapless looping), `.ambient` session |
| Widget | SwiftUI + WidgetKit (iOS 26) |
| Lock screen widget | SwiftUI accessory family |
| Watch app | SwiftUI on watchOS 26 |
| Watch complications | WidgetKit on watchOS 26 |
| Watch ↔ phone sync | WatchConnectivity (`WCSession`) — App Groups don't cross the device boundary (§2.5) |

### 3.0 Design principles (non-negotiable)

- **Strict Human Interface Guidelines compliance.** Native components first; custom UI only when Apple has no equivalent. No reskinned navigation bars, no custom tab bars, no fighting the OS conventions.
- **Liquid Glass throughout.** All chrome surfaces use Apple's translucent material from iOS 26 — sheets, toolbars, tab bars, popovers, alerts. Concentric corner radii respected everywhere. Don't fight the glass aesthetic with hard-edged custom panels.
- **Concrete Liquid Glass usage - always via the `SharedUI` helpers.** Glass is applied through a family of `SharedUI` view helpers, **never the raw SwiftUI APIs**, because glass doesn't render in the offscreen snapshot path (Conventions §13.2.3): **`glassProminentButtonStyle()`** for standard primary CTAs (wraps `.buttonStyle(.glassProminent)`, the glass equivalent of `.borderedProminent`), **`glassButtonStyle(tint:)`** for the translucent glass CTA that sits *over the water scene* (onboarding / completion / the new-tank-flow pickers / the paywall - Stack §3.1.1). Untinted it is clear glass; a `tint` washes it for a control that must out-compete the scene rather than sit in it, which every control that moves a screen forward now takes, and **`glassSurface(in:interactive:)`** for custom capsule/card surfaces (wraps `.glassEffect(.regular[.interactive()], in: <shape>)`) - the quick-stat pills (§3.15), the in-scene sound toggle, the theme/species/journey picker cards, and the paywall plan + comparison cards, grouped in a `GlassEffectContainer` where several sit together. **These helpers fall back to an opaque surface** - `.borderedProminent` for buttons, an opaque `.secondarySystemBackground` fill for surfaces - when the writable `pixfinGlassEnabled` environment flag is off (snapshot tests) **or** the user has **Reduce Transparency** on, so the fallback doubles as a real accessibility behavior, not just a test seam. Toolbar items get system glass automatically - **every** bar item, not just `Button(role: .close)` and menu/destructive ones - so a bar button takes no style helper at all, and reaching for one only makes it match the bar less well: `glassProminentButtonStyle()` is the accent-*tinted* variant and renders a filled pill beside the back chevron's clear capsule, while `glassButtonStyle()` is not a bar style at all (see below). Content-showcase surfaces stay non-glass on purpose (the paywall "peek" preview tiles keep a neutral `.tertiary` frame so the imagery reads cleanly): **consistency of purpose beats consistency of material** - controls are glass, showcase content is not.
- **Liquid Glass hit-testing gotcha (enforced convention).** A `.glassEffect` fill is render-only and contributes **no touch hit-region**. Swapping a control's opaque `.regularMaterial`/fill background for `.glassEffect` therefore silently collapses its tappable area to the drawn glyphs, leaving dead zones (a card's empty area, a toggle's padding). **Every interactive glass surface (`glassSurface(...)`, or a raw `.glassEffect`) must declare a `.contentShape(<shape>)`** covering its full frame. This bit the quick-stat pills, the sound toggle, and every selectable card during the material→glass migration; `glassProminentButtonStyle()` / glass `.buttonStyle` buttons are unaffected (the style manages its own hit region).
- **No design system reinvention.** SwiftUI's built-in `Material`, `Shape`, type ramp, color tokens, and animation curves (plus the iOS 26 Liquid Glass APIs above). Pixfin's identity lives inside the SpriteKit aquarium scene; everything around it is stock iOS that users immediately recognize.
- **HIG over personal taste.** When a design choice conflicts with the HIG, the HIG wins. Enforced in code review (even solo) and on TestFlight via the "does this look like a stock Apple app with a custom scene?" smoke test.
- **No competing visual languages.** The aquarium scene uses 2D cartoon art (Flash-cartoon aesthetic — bold outlines, smooth shading, flat-shaded color; naturally-proportioned marine creatures with realistic anatomy, not anthropomorphic mascots); the chrome uses Liquid Glass. They no longer live in *separate* rectangles: since the water scene became a shared SwiftUI background (§3.1.1), the glass chrome layers **directly over the water** on onboarding, the new-tank-flow pickers, and the tank's empty/active/completed states — kept legible by the `sceneOverlay*` text/nav helpers rather than by spatial separation. The invariant that still holds is *role* separation: the cartoon creatures stay inside the SpriteKit scene (never in navigation), and navigation controls stay Liquid Glass (never cartoon).

### 3.1 Tank rendering pipeline

A tank screen is three stacked layers, back to front: a **shared SwiftUI water background** (`TankBackgroundView`), the **SpriteKit creature scene**, and the **over-water SwiftUI chrome** (glass CTAs / pills / bars).

```
TankFeature.State
    ↓ (TCA observation via @ObservableState)
TankBackgroundView (SwiftUI · TankBackground)          ← themed gradient + light rays + ambient particles
    ↓
creature scene (CreatureSimulationView → SpriteKit)    ← central creature node, water shader
    ↓
over-water chrome (glass CTA · pills · bars)           ← SharedUI glass + sceneOverlay helpers
    ↓ (SKScene update at 60fps tick)
GPU
```

The SKScene reads the latest TCA state via a `WeakStoreReference` and updates node positions/animations on each `update(_:)` tick. State changes flow one-way: TCA → SpriteKit; touch events flow up: SpriteKit → store action. The water background and the chrome are plain SwiftUI (so they render through the offscreen snapshot path); only the creature and the ambient-particle layers are SpriteKit/Metal.

### 3.1.1 Shared water-scene background (`TankBackground`)

The water backdrop is **not** part of the SpriteKit scene — it is a reusable, store-less SwiftUI view, `TankBackgroundView`, in its own leaf target `Sources/TankBackground/` (depends only on `Models` + `SharedUI` + `AppDependencies`). It renders a themed vertical gradient (`TankWaterGradient` + hue rotation), an optional crepuscular light-shaft overlay (`LightRaysView` — pure-SwiftUI `Canvas`, `.moonlight` / `.twilight` / `.canopy`, set by six journeys), an optional broken-surface layer (`SurfaceShimmerView` — pure-SwiftUI `Canvas`, drawn only where the weather falls into the water), and a SpriteKit ambient particle field (`TankParticleLayer` / `TankParticleDriver`, gated on the `pixfinTankParticlesEnabled` snapshot seam), drawn at one standard density and pace whatever the `progress` (below).

**The three pure-SwiftUI pieces live in `SharedUI`, not here.** `TankWaterGradient`, `LightRaysView` and `SurfaceShimmerView` sit there because the share cards draw water too (§3.1.2): `TankBackground` depends on `SharedUI`, so a view both need has to sit at the lower level — the same move `ParticleEmitterFactory` made when the creature scene and the backdrop both wanted it. Only the SpriteKit half (`TankParticleLayer` / `TankParticleDriver` / `RainCurtain`) is still `TankBackground`'s own, which is also the honest split: what stayed is exactly what cannot render offscreen. Four initializers cover every caller: `palette:` (ad-hoc), `journey:`, `keyframe:`, `theme:` — each takes an optional `showsDepthLayer` (default **off**).

**Particle textures are procedural, never image assets.** Every texture in the emitter factory is code-generated — `sharedDotTexture` is a 12pt `fillEllipse`, `glowTexture` a 32pt `CGGradient` — and the six shapes added since follow that rule rather than shipping art. All are white silhouette masks on a 32pt `UIGraphicsImageRenderer` canvas with `filteringMode = .linear`; `particleColor` + `particleColorBlendFactor = 1.0` supply the tint at runtime, exactly as every existing kind does. **Petal** is an ovate `CGPath` blade — two Bézier flanks meeting at a *notched* tip, the notch being what distinguishes sakura from plum. **Maple** samples a polar radius function rather than hand-placed control points, so lobe count and cut depth stay tunable: `r(θ) = maxR · pow(abs(cos(lobes · (θ − π/2) / 2)), sharpness)` with `lobes = 5` and `sharpness ≈ 0.35` (lower = deeper cuts), fanned across the upper ~215° plus a short stroked stem. Serration is skipped — it is sub-pixel at the rendered size. **Baitfish** is a spindle body closed by a *forked* caudal fin; the fork is the one detail worth spending geometry on, because without it the fin collapses to a triangle and the fish reads as an arrowhead pointing the wrong way. It faces **left**, because `SKEmitterNode` never orients a particle to its velocity — heading has to be baked in, and the school is emitted and drifts leftward. **Petal raft** transforms one origin-centred petal four times into a clump; overlapping fills merge under a single `fill()`, so the result is one irregular silhouette rather than four petals. **Snow crystal** is a 6-fold dendrite, **stroked rather than filled** — a dendrite is linear, and a filled hexagram reads as a star rather than as ice; `crystalLineWidth` is the number to watch, since the crystal renders near 15 pt and thinner strokes lose the branches. **Tomoe** (the whitewater swirl) walks a tapering tail around a circular spine, sampling a function the way the maple leaf does so sweep and head size stay tunable; its head is capped with two quadratic curves rather than `addArc`, whose direction flips with the context's handedness — a trap in a y-down canvas.

**Amazon's four continue the rule and add two hard-won lessons.** **Samara** (`.seedfall`) is a maple key: a seed lobe **fused into** a broad asymmetric blade, near-straight on the inner edge and bulging on the outer, widest in its outer half. Its lobe sits **off the canvas centre**, and that is load-bearing rather than cosmetic — `SKEmitterNode` rotates a particle about the texture centre, so off-centre mass turns plain spin into an orbit, which is what autorotation looks like. Same class of trick as baking the heading into the baitfish. **Raindrop** (`.rainstrike`) is the odd one out twice over: it is a **shed bubble rather than a whole particle**, and its journey is not an emitter field at all. See the *rain curtain* note below — the drop and its wake are separate objects, so this kind is only the wake, and the drop is a sprite drawn from `raindropBulbTexture`.

**That drop is a teardrop, point up, and it was a plain circle first.** The circle was the more honest physics — a drop suspended in water genuinely is a sphere — and it was unreadable, because at 10pt a circle is a dot and a dot says nothing about water. Legibility beats accuracy for a silhouette that small. It is also only safe to draw *now*: this kind failed four times as a bulb over a tapering tail, reading as an exclamation mark every time, but that was one composite texture and the **gap** between bulb and tail is what made it punctuation. Splitting the drop from its wake removed the tail, so there is no longer anything attached to form a glyph with. It replaced a splash coronet, which drew the moment *after* the drop rather than the drop, once the journey became a falling curtain. **What keeps it out of punctuation is the count, not the shading.** A ball under one tapering stroke is an exclamation mark however it is shaded — the failure this kind hit four times — and a ball under eighteen discrete bubbles has no glyph twin, because no glyph is a dotted column. The bubbles are unevenly sized and spaced on purpose (an even column of equal dots reads as a printed rule), have no connecting thread (one was tried and reads as beads on a string), and their radii are floored near 1pt on screen rather than tapering to nothing, for the same resolution reason the snow crystal records. The first cut of the current shape omitted the wake entirely and read as rain falling through *air*: correct for a sky, wrong for a tank where the whole layer is already below the surface.

**Four further cuts of the raindrop were needed, and only the last one was about anything but proportion.** (1) A wake tapered smoothly out of the bulb is one solid outline and reads as a spike; it has to be visibly *thinner*, a step rather than a taper. (2) A wake correct on the canvas can be invisible at the size it ships — the whole column on an alpha ramp averaging under half left a ~2pt feature that did not survive the downscale. (3) A wake as long as the canvas is still short: 30pt of a 32pt square cannot dwarf the drop the way water does. (4) **A wake drawn into the same texture as its drop cannot be right at all**, however it is proportioned — see the rain curtain below. **Judge a silhouette at its rendered size and against its real subject, not on the canvas**; and when four cuts of one shape all fail, stop redrawing and check whether the shape is the wrong unit. **Eye pair** (`.eyeshine`) is two narrow *vertical* almond lenses — vertical is what reads reptile, since a round pupil is a mammal and two circles are the plain dot this whole rule exists to avoid — and it is the only texture drawing two separated objects as one particle. **Lily petal** (`.lilypetal`) is an **obovate** blade at aspect 2.0 against the sakura petal's 1.6 — narrow where it attaches, widest past the middle, blunt at the apex, with **no notch** (the notch is the sakura signature, so its absence is a statement rather than a missing detail). The width profile is two smoothsteps meeting past the midpoint rather than a symmetric `sin(πt)`, because a symmetric profile is a lens and cannot put the widest point anywhere but the centre — which is the one thing that makes a petal obovate rather than lanceolate.

**It was a 5.2:1 lance-shaped strap first, and that was simply the wrong plant.** *Victoria amazonica* carries dozens of broad obovate petals; a 5.2:1 strap is a sedge blade. The colour note was doing all the work of saying which flower this was while the geometry contradicted it — and it also made this the eighth flat sliver in a catalog that already had seven. Two proportions then took iterating, and both fail in named ways: **an apex tapered to 55% of the widest point necks in and rounds off into a gourd**, and one tapered to nothing is a lance again, so blunt here means *barely narrowed* (90%). And **the sideways bow has to be much smaller on a broad blade than on a strap** — against an asymmetric width profile it drives the leading flank non-monotonic, which is the gourd again from the other direction.

**Two failure modes cost several iterations each, and both generalise past these shapes.** First: **a `sin(πt)` camber returns to zero at the tip, which hooks a tapering blade back over its own base and turns any silhouette into a comma** — i.e. into the tomoe, which the catalog already has. Both the samara and the lily petal drew commas until the camber became monotonic (a quarter-sine lean) and, for the petal, smaller than its own half-width so the inner edge stays straight. Second, and more general: **a compact blob at one end of a tapering stroke is an exclamation mark at every rotation.** The splash crown replaced a bulb-over-tail-plus-beads drawn four different ways — reading the offsets both ways, slimming the head, leaning the column, scattering the beads — and every cut read as punctuation; flipping it end-for-end only gives you `¡`. Since `.rainstrike` pins its rotation near zero it always presents upright, so there was no escape inside that topology. **When a new shape reads as a glyph, change the topology rather than the numbers.**

**`.rainstrike` is a raindrop again now, and the exception is precise enough to be worth stating.** The lesson above holds: what made those four cuts punctuation was the **gap**, since an exclamation mark is a stroke above a *detached* dot. A tip fused into its own bulb has no gap and therefore no glyph twin — it is `drop.fill`, which reads as water everywhere it appears. The other half is context: those cuts were drawn for a particle that punched in and reversed, so each was read alone, whereas these fall in a parallel curtain and a field of identical shapes all travelling one way reads as rain whatever the individual silhouette is. **A silhouette that fails in isolation can still work in a field, and vice versa — judge it in the layer it will actually ship in.**

**A kind may be drawn as several *variants* at once, either colours or shapes.** `particleColor` belongs to the *emitter* rather than the particle, so one emitter cannot give its particles different colours; the per-channel `particleColorRedRange` family varies colour per particle but only *continuously* around one base, which yields a smear through every intermediate mix rather than a few distinct animals. `ParticleEmitterFactory.tintVariants(for:)` therefore lists a kind's colours and the renderer draws one emitter per entry, splitting the birth rate between them — so adding a tint changes the mix on screen and never the density. Ctenophores earn it: comb rows refract light into colour, and which colour depends only on the angle you catch one at, so a field of them genuinely is several colours at once. **The lily earns it differently, and the difference is worth noting** — a ctenophore is one animal that *is* several colours, while *Victoria amazonica* opens white on its first night and is pink by its second, so a pond in flower carries two states of the same flower a night apart. Same mechanism, one for simultaneity and one for elapsed time.

**`shapeVariants(for:)` is the same fan-out one axis over**, returning textures instead of tints, and `.driftingCreatures` is its only user: a fish, a jellyfish and an octopus in one layer for the empty tank. A kind is normally one silhouette on purpose — that is what makes a journey's layer recognisable — and this exists for the one layer whose subject is *variety* rather than a species. It forced one renderer change worth knowing about: **ink is now averaged across the variants rather than read off the first emitter.** A tint split leaves every emitter the same texture so the average *is* the value, but a shape split does not, and pricing three silhouettes as whichever happened to be first would set the layer's density by an accident of ordering.

**The fish is `.baitfish`'s own texture, reused rather than redrawn**, and that is also what set the style for the other two. The baitfish is about as spare as a shape can be while still naming its animal — a lens body and a forked triangle, two paths, no fins — so the jellyfish and the octopus are built to match: a bell and three straight tentacles, a mantle and five triangular arms. An earlier cut drew them with a ruffled oral mass, four wobbling filaments and six curling arms sampled at 21 points each, on a private 48pt canvas; it was a different drawing language sitting next to the fish, and detail at this size is mush regardless. **The rule for anything added to this layer is fewer marks, not more.**

**The octopus and the jellyfish are the pair at risk** in any such set — both are "a body with things hanging off it", and *simplifying makes that worse, not better*. Three things carry the difference and none is optional: the jelly's bell is **wider than tall** while the octopus mantle is **taller than wide**; the jelly's tentacles hang **inside** the bell's width while the octopus arms splay to **twice** the mantle's; and the tentacles are parallel while the arms radiate. One drawing detail is load-bearing too: **each dome is two quad curves with cornered control points, not one across the whole span** — a single quad is a parabola and peaks, which reads as a tent rather than a bell.

**`marine-snow` was the last shaped-kind holdout, and it is the only *irregular* silhouette in the catalog.** Marine snow is not snow — it is amorphous organic detritus, ragged and asymmetric under a camera — and it drew the plain 12pt circle, which is the one shape it definitively is not. Its outline is now sampled from a polar radius function like the maple leaf's, deformed by three harmonics that put the widest radius at 2.3x the narrowest. **Low frequencies only**: irregularity here has to be coarse, because fine noise is exactly what downsampling removes, so a high-frequency outline would arrive on screen as the circle it exists to escape. One texture serves every particle, so the kind also gained a full rotation range it never had — without a random start the same lumps face the same way on every floc and the field reads as a printed motif. It is deliberately the one recent kind that did **not** grow: coverage trades area against count, this journey's identity is the count, and because a ragged floc fills less of its canvas than a circle does, the fall actually comes out denser than before. Only `freshwater-drift` still draws the shared dot.

**`quiet-pond` drew the plain shared dot until `.duckweed` replaced it, and it was the worst place in the app to do that.** `.pollen` renders at 3.6pt — joint-smallest in the catalog — so the free tier's calm alternative scene was also its most generic-looking, on content every user sees. Duckweed is what a pond still enough to be called quiet actually looks like: flat floating fronds, each trailing a single root, drawn as a settled clump the way `petal-raft` is. `.pollen` itself stays, because `sunset-reef` genuinely wants gold motes in low light.

Two details carry it. **The roots are the whole shape**: a frond without one is an oval blob, so they are stroked before the fronds are filled (the fronds then cover the joins, and the plant reads as one object rather than a line touching a leaf), and `duckweedRootWidth` is the number that decides whether they survive downsampling. And **its rotation is bounded** where every other drifting kind tumbles freely — petals and leaves have no correct way up, but a root that swings past horizontal stops reading as hanging, so duckweed gets a small initial tilt and a turn too slow to invert one across a whole lifetime. It is also the only kind with **no vertical acceleration at all**: it floats, and a mat that sinks is just a leaf.

Colour is pushed well toward yellow — a botanically honest green would sink into Freshwater's cool green-blue water, which is the same reason `.pollen` read there at all.

**A streak was tried first for the whitewater and was the wrong answer.** A tapered falling comet is not a dot, but it is not an *object* either — it reads as rain, which is a generic. 巴 tomoe is what Japan has drawn whirlpools with for centuries, so on a 登竜門 waterfall it is the native symbol rather than a decoration; it is also physically truer, because water at the foot of a cataract churns rather than raining. And a swirl reads correctly at **any** rotation, where a streak must point the way it travels — so unlike the streak it is free to spin, and the spin is what finally makes the layer read as churn.

**One layer in the app belongs to a creature rather than to a journey, and it is deliberately outside the `ParticleKind` vocabulary.** The electric eel carries a permanent crackle of discharge — a forked, stroked spark drawn on the same procedural rules as every other texture — emitted around the creature in `TankScene` wherever it is raised. `ParticleEmitterFactory.makeElectricSpark(reduceMotion:)` builds it; `ElectricAura.emits(species:)`, beside it in `SharedUI`, decides who gets one, keyed on `Species.id` and blind to the theme, the journey, the growth stage and both bars.

**It is not a `ParticleKind`, and the reason is what the enum is *for*.** Every case there is a journey's ambient layer: authored on a keyframe, driven by `ParticleConfig`, and drawn at the one particle standard so no scene reads busier than another. An aura is none of those things — it belongs to an animal, it follows that animal around the tank, and it crackles at its own rate around a body, which a standard priced for a field across the whole scene would flatten. Adding a case would also have entered it into the journey picker's icon table, where a creature effect has nothing to name, and into four `allCases` suites asserting journey invariants about it. It follows **`raindropBulbTexture`** instead — the existing precedent for a factory-owned asset the kind vocabulary does not cover. A second species wanting its own effect goes the same way; a fifth or sixth is the point at which a creature-effect registry starts to earn itself.

**Two mechanics carry it, and both are borrowed rather than invented.** `targetNode` is set to the scene, so each spark is handed to scene space at birth and stays where it was shed while the eel swims on — the same mechanism the rain curtain's wake uses, and without it the whole live field is dragged along and the crackle looks painted onto the sprite. And the field is sized from `creatureNode.size` rather than its rendered extent, deliberately ignoring `setScale`: that carries the swim's per-frame scale oscillation, and a field breathing with it would read as the charge pulsing rather than as a creature moving. `size` still tracks the tank-size scale, so the aura grows with the creature on an iPad exactly as the transition's glow ring does. The box is the sprite grown by **one reach on all four sides**, so the discharge surrounds the animal by the same distance whichever way you look from it — a charge is in the water around a body, not on it, and a field confined inside the silhouette reads as sparks stuck to the artwork. **That single reach is keyed to the sprite's width, and deliberately not to each axis in turn.** It was a pair of per-axis multipliers first, and a fraction of each axis necessarily buys less room on the shorter one, so the factor that cleared the eel's flanks generously left the field clipped close above and below it; one number keyed to one axis removes that asymmetry by construction rather than by keeping two in agreement by hand. **The reach is paired with the emitter's birth rate** and neither moves alone: a rate is particles per second while what is read is particles per *area*, so reaching further on its own spreads the same sparks thinner and looks like the effect failing rather than growing.

**The tank is not the only view that can draw it**, so both mechanics live in two `TankScene` helpers rather than inline: `mountElectricAura` (the emitter, its `targetNode` and its place in front of the creature) and `electricAuraField(around:)` (the field). `CreatureShowcaseView`, which draws the creatures on onboarding's naming, meet and rating pages and in page one's drawn tank, mounts and sizes an aura with the same two, so a crackling creature drawn there cannot drift from the tank's. The old tour's third page, `depth`, drew the eel through it until the eel gave its place to a dolphin, and that page has since gone (Features §3.10).

**The creature carousel draws it too (the tour's companion page and the new-tank gate's paywall, Features §3.10 and §3.16), and that is why the decisions live in `SharedUI`.** The carousel's target is a leaf that depends on no feature target, so it cannot link `CreatureSimulation`; who crackles and how far the field reaches are `ElectricAura.emits(species:)` and `ElectricAura.field(around:)`, beside the emitter, and `TankScene`'s two helpers forward to them. The carousel draws its creatures as SwiftUI images rather than sprite nodes, so its crackle is a transparent `SpriteView` laid over the eel's sprite and sized to the field around the sprite as drawn. The field is wider than a carousel cell - the reach is a fraction of a long animal's length - so the cell's rounded edge cuts it, as a tank's glass cuts everything else in the water.

**Reduce Motion keeps the cue and drops the flicker**, which is a stronger requirement than the usual vection argument — a fast crackle is a flashing light, and this one is permanent rather than a one-shot flourish. Suppressing it outright would erase how the species is recognised, so what changes is the *rate of change*: about a third as many sparks are born per second, each lives three times as long and drifts a quarter as fast, and each fades in and out instead of snapping on. Roughly as many are on screen at any instant; far fewer are appearing or vanishing. **Do not "simplify" that into emptying the layer** — birth rate times lifetime is the number that must not collapse, and a test asserts it.

*(The eel's own art has not shipped, so until it does the sparks crackle around the `bolt.fill` placeholder — which is the same glyph, and reads as redundant. It resolves itself when the Amazon sprites land; it is not a reason to hold the effect.)*

**Every ambient layer is drawn at one standard: the same density and the same pace in every journey, at every point of it.** A full tank's water is a fresh tank's water; progress is carried by the creature, the scenery and the hue, never by the particles. The standard is `blackwater-night` as it stood on its first stage, chosen by eye as the calmest scene in the catalog: `TankParticleDriver.standardCoverage`, 0.005184 of the screen, and `standardSpeed`, a 30 pt/s peak. The coverage is the old density floor, 0.0064, under that journey's 0.81 correction for its bright eye pairs on near-black water - folded into the standard rather than left on the journey, so no journey trims anything and every other scene carries 19% less ink than its old first stage did.

**It replaced two ramps, and the reasons they went are the point.** Density ran from 0.0064 of the screen on a fresh tank to 0.0276 on a full one, pace from 30 to 150 pt/s, and a leftward current strengthened beside them, so every tank grew four times busier and five times faster as it was walked. Before the ramps, journeys authored their own speed and intensity, which predicted nothing you could see: a per-kind base speed spanning 10x multiplied by a per-journey speed spanning 4.7x, both swamped by the current. One standard is uniform in both directions - across journeys, and across a journey. `river-storm`'s rain is the one layer off it (below).

**The tick scales the kind's whole motion profile, not just its launch speed** — `particleSpeed`, `particleSpeedRange` and both accelerations, by one factor. That is what makes it safe: multiplying a trajectory's velocity and acceleration by the same number leaves its shape untouched and changes only its size, so `.whitewater` still gathers speed as it falls and `.snow` still blows sideways — they just cover more or less ground. Setting `particleSpeed` to the target directly would *not* work: aiming `.whitewater` downward at 30 and then letting its −28 gravity work on it for 2.6s lands it near 100, while `.eyeshine` at 30 with no acceleration stays at 30.

**`ParticleConfig` carries no density, and pace only as a trim.** `speed` defaults to 1.0, the standard itself, and exists for a scene drawn smaller than the screen: the paywall carousel's cells are tanks at a third of the height and take a third of the pace. **Never set it on a journey**; a catalog test fails if one does. An `intensity` trim for per-journey density went with the ramps - its only user was `blackwater-night`'s 0.81, now inside the standard. The non-tank backdrops (Still Water, Open Water, Kelp Garden) used to trim their pace to 0.2 of the ramp so a full tank's pace would not read as restless behind content; with no full tank's pace left they draw at the standard like everything else.

**One journey leaves the ambient field altogether, and it is the one layer off the standard.** `river-storm`'s rain is not the water — it is weather falling into it — so `ParticleConfig.motion` carries a second case, **`ParticleMotion.fallingBand(travelFraction:)`**, and `river-storm` is the only journey that uses it. It changes three things at once:

- **What renders it.** Not the journey's ambient field: `river-storm` is drawn by the **rain curtain** below — a small pool of real nodes for the drops, plus one plain emitter for the froth in the strip. The coverage rule still decides its count; only the rendering differs.
- **How long it lives.** The lifetime is **solved, not authored** — `distance / speed`, where distance is `travelFraction` of the live scene height. That makes the travel a real invariant: a third of the screen on a phone *and* on an iPad, and a third of the screen under Reduce Motion too, which lowers the pace and lengthens the life to match.
- **What drives it.** Its own pace and density, `TankParticleDriver.rainSpeed` (150 pt/s mean) and `rainCoverage` (0.0276 of the strip it falls through): at the standard a third of the screen takes ten seconds to fall and buys two or three drops, which reads as slow bubbles rather than a storm. Like every layer it holds them from the first step of the journey to the last. Reduce Motion drops it to the standard's pace and half the standard's density.

**The rain curtain — the one layer whose drops are not an emitter field.** `river-storm` renders as a pool of `SKNode`s, each a drop sprite plus an `SKEmitterNode` whose `targetNode` is the scene. That last detail is the entire mechanism: `targetNode` hands each particle to scene space at the moment of birth, so the bubbles **stay where they were shed** while the node that emitted them travels on.

It is worth recording why nothing cheaper works, because five cuts were spent finding out. A drop and its wake move differently — the drop falls, the bubbles do not — and **one sprite has exactly one motion**. Every attempt to draw both into a single texture therefore slid the whole column down with the drop, which reads as an object being carried rather than a track being left. `SKEmitterNode` offers no way out: it cannot scale a particle on one axis (so a trail that literally lengthened would stretch the drop with it), and a particle cannot itself emit. Leaving a trail is a thing only a *node* can do.

**The drop is braked, not dropped, and the brake is meant to be seen.** A linear `moveBy` reads as a bead sliding down a string; a drop entering water is drag-limited, so the descent follows a normalized `1 − e^−kt` — it arrives at roughly **3.5× the mean pace and is down to an eighth of it as it dies, a 30× spread**, while still landing exactly on the travel distance whatever the braking constant is. That constant ran at half its current value first, which is only a 6× spread — a brake you have to be told about rather than one you can watch. **The ceiling on it is the frame rather than taste**: entry pace is `k / (1 − e^−k)` against the rain's own 150 pt/s, so the current value punches in near 530 pt/s ≈ 8.8 pt per frame at 60 fps, still inside the 14 pt bulb; push much past that and successive frames stop overlapping and the drop reads as a dotted line instead of a fast object. It fades out over the last half of the fall rather than being switched off, which also hides the reset: a drop is already at zero opacity by the time it returns to the surface. **The fade is authored in time and read in depth, and under a hard brake those are very different** — that last half of the clock is only the last fifth of the distance, because that is where all the slow part of the fall lives, so the drop holds full brightness while it is visibly braking and then dissolves over the crawl. That is the right way round: the deceleration only reads while the drop is still bright, so don't "fix" the fade to start earlier without re-checking that. The fade-*in* moves the **other** way for the same reason, because it is a pop-suppressor rather than a phenomenon: it also gates the shed rate, so leaving it long under a hard brake pushes the top of the bubble column down with it and leaves the drop punching through bare water above its own wake — it was shortened to keep the drop lit, and shedding, by the same depth it always was. Position, opacity and shedding are all driven from one normalized clock in a single `customAction`, rather than three parallel actions that could drift apart — and a dissipating drop sheds proportionally fewer bubbles, so the column fades with it instead of new bubbles appearing out of nothing. Because the drop slows as it goes, a constant shedding rate leaves the bubbles **bunched near the drop and sparser toward the surface**, which is what the reference photographs show.

**The drops fall slanted, and that is the difference between a squall and a shower.** They were dead vertical until the wind was added, which is the one thing no weather does — a curtain of parallel vertical tracks reads as falling, never as being blown. The slant is a **shear**: how far the wind carries a drop sideways over its whole fall, authored as a *fraction of the fall* (`TankParticleDriver.rainShearFraction`, −0.3 ≈ 17° off vertical) so the angle is identical on a phone and an iPad. **Negative is leftward**, the way every coherent drift in the app runs (the baitfish school, the duckweed and petal rafts), so a falling band and an ambient field would agree rather than shearing against each other.

Four things about it are load-bearing. **It is applied in proportion to the distance fallen, not to elapsed time** — one `descent` drives both axes — which makes the path a *straight line at a constant angle* rather than a hook, is what isotropic drag actually produces (drag scales a velocity without turning it), and means the drop's rotation is set once at build rather than per frame. **The wake slants for free**, because `targetNode` deposits each bubble wherever the emitter was when it was born, so the column leans exactly as far as the wind had carried the drop by that depth. **The drop leans away from its path**, not into it: the bulb is a teardrop whose point *trails*, since a decelerating drop presents its blunt end forward. And **each column jitters its own angle** by ±15%, because every drop on the identical slant reads as a printed hatch — the same failure the ragged `.marineSnow` floc and the random-start rotations exist to avoid, with the same fix.

**The wind costs density, and the budget buys it back.** A sheared drop starting at the upwind edge has left the frame by the bottom of its fall, so the spawn band is widened by the shear *on the upwind side only* — otherwise the upwind edge opens into a widening wedge of clear water as the band deepens. Only the screen's worth of that band is ever visible, so the rain's coverage would silently buy proportionally fewer visible columns (well over a tenth of them on a phone) unless the count is divided by the visible share, which it is. This is the one place a geometry change could quietly undo a layer's density, which is why the correction sits beside the count rather than in the curtain.

**Reduce Motion blows the storm out to vertical**, and that is a deliberate departure from how the rest of the band is treated — RM otherwise only slows the fall and thins the count while leaving the geometry alone. A horizontal flow across the full width is the strongest vection this renderer can produce, and shear is exactly that, applied to the rain. The band still falls, still sheds and still froths; it just stops streaming sideways.

**The surface the rain falls into is drawn too, and at a glance it does more work than the rain does.** `river-storm`'s drops were the only thing in that scene that moved: they fell through the top third and the froth hung in the strip with them, while the *water* they were entering sat as still and as smooth as every other journey's — so the storm read as an effect placed over water rather than as weather happening to it. **`SurfaceShimmerView`** is the water's half of the event, and a viewer reads "storm" off an agitated surface before they resolve an individual drop.

It is a pure-SwiftUI `Canvas`: a gradient band brightening the entry line, plus a field of small wide specular glints scattered under it, each breathing at its own rate and phase. **Positions are fixed and only brightness moves** — a field that travelled would be optical flow, where an incoherent twinkle is the "small, ambient, non-translational" motion Conventions §6.8 is not aimed at. Placement comes from **golden-ratio (Kronecker) sequences rather than a seeded RNG**, which spreads more evenly than random draws at these counts (no clumps, no bald patches) and needs no seed at all, so the live backdrop, the share card and a snapshot land on the identical field by construction rather than by threading one number through three call sites.

Four decisions are worth keeping. **It is derived from the band, not authored** — a hammered surface is what a `.fallingBand` *is*, and no journey wants one without the other, so it is read off the keyframe's own motion rather than taking a new `Keyframe` field; the electric aura's rule applies, and it becomes authorable the day a second scene wants a broken surface without rain. **It fills the band rather than skimming the top of it**, and the first cut got that wrong in a way no amount of amplitude would have fixed — see the paragraph below. **Its clock is an input, not a read** — the live backdrop drives `time` from a `TimelineView` at 30 Hz, while a share card and a snapshot both pass nothing and get a reproducible image, which is what earns this layer a real baseline rather than the "absent from snapshots" treatment the Metal particle field gets. And **the oscillation is held an order of magnitude under the 3 Hz photosensitivity threshold**, at roughly 0.8 Hz before each glint's own rate multiplier — this is the only effect in the app with any flicker in it, so it is kept well clear rather than merely inside the line.

**Reduce Motion freezes it rather than dropping it**, which is the opposite treatment to the shear above, on the attention pulse's precedent. The still form is a brighter, broken band at the surface, which still says the water is disturbed; removing the layer would take that information away, and §6.8's rule is that a suppressed cue must leave an equivalent non-motion one. Here the cue is mostly non-motion already. The frozen frame is a *varied* one, because each glint sits at its own phase.

**The first cut of it was invisible on device, and both faults are worth writing down because neither would have been found by looking at the code.** It shipped at 42% of the band with a squared position weight and a steep falloff, which is a defensible way to draw a surface skin — on a canvas whose top edge is the top of the *visible* water. **The tank's is not.** The water is full-bleed under the chrome, so on a 6.9" capture the status bar, the creature's name, the pill row and the day line together cover the first **~122 pt**; a 134 pt shimmer put **91% of itself behind them** and left an 11 pt sliver at the dimmest end of its own falloff. Measured off a screen recording, the row-median brightness down the water was a perfectly smooth monotonic gradient with no knee at the band edge at all. **Anything drawn at the top of a full-bleed tank has to clear ~122 pt before it counts as drawn**, and the rain only escapes this because it falls out from under the chrome. The fix was to fill the band, flatten the falloff to linear and leave the surface emphasis to the position weight alone — two curves multiplying each other is how the first cut went so dark so fast.

The second fault was quieter: **`blendMode` was set on the `GraphicsContext` rather than on the view.** Inside a `Canvas` that blends each glint against the canvas's *own* backing, which is transparent, so `.plusLighter` reduces to "draw the source" and the whole layer then composites onto the gradient as a plain source-over wash — close to nothing on bright Light-mode water. As a SwiftUI `.blendMode(.plusLighter)` modifier it blends against the siblings beneath it in the `ZStack`, which is the water, which is what was wanted. **The general form: a `GraphicsContext` blend mode composites within the canvas, never against what the canvas is sitting on.**

**Made visible, it then read as the wrong material, and that took a third pass.** Solid-filled ellipses of uniform shape land as small pale lozenges floating in the tank — objects, drawn on — where light broken on water has no boundary at all; the deep ones were worst, since a crisp fleck three hundred points below any surface reads as debris rather than as disturbance. Two changes: each glint is filled with a **cored radial bloom** instead of a flat colour (the same move `ParticleEmitterFactory` makes for bioluminescence and fireflies — an edge is what separates a thing from a light), and the depth falloff went from linear to **1.4**, halving the deep stragglers while leaving the fade at about a half on the chrome line. Two mechanical notes travel with that. A radial gradient is always **circular**, so an elongated bloom has to be drawn as a unit circle under a scale transform — clipping a circular gradient to a 10:1 ellipse fades it out long before the ends and hard-cuts both tips. And a cored bloom carries **0.42 of the ink** a solid shape of the same bounds does, which is why the glints grew 1.4 and `peakOpacity` came up with them: soft *and* fainter walks straight back into the invisibility the layer had just climbed out of.

**Lightning is the third weather layer, and the cheapest of the three.** `StormFlashView` is one gradient fill per frame: an occasional slow swell of cool light entering through the surface and dying away by three-quarters depth. It adds no motion at all — nothing translates, nothing travels, the column simply brightens and fades — and it is the only cue in the scene that says the storm is *bigger than the frame*, where the rain says it is raining and the broken surface says the rain is hitting the water. It sits **above** the rain rather than under it, because a strike lights the drops as well as the water they are falling into; and still inside the backdrop, so it stays under the creature and under the chrome, neither of which should flash.

**It is a swell rather than a strike, and that is a safety decision before it is an aesthetic one.** A real strike snaps on in under 50 ms and can double- or triple-flicker; this rises over 0.15 s, decays over 1.25 s, and never repeats within a strike, which puts it at roughly **0.125 Hz — 24× under the general 3 Hz flash threshold**. That margin is the whole argument for shipping any flash at all in an app that otherwise has none, so it is asserted in a test rather than left to a constant. Underwater the swell is also the *truer* rendering: a strike above a churning surface reaches a diver diffused through the water column, not as a snap — and the **decay, at eight times the rise, is what carries that**, rather than the onset.

**Both of those numbers moved once, and the reasons generalise.** The first cut ran a 0.30 s rise every 14 s and read as nothing at all — measured off a screen recording it fires exactly as designed, putting **+14% on the water's mean luma**, and the user still could not see it. Two separate faults. **The interval was sized against a storm rather than against a session**: a look at the tank is ten seconds, dozens of times a day, so most sessions contained no strike and the layer might as well not have shipped; halving it to 8 s makes a ten-second look reliably catch one. And **a luminance change is read as a flash by its onset, not by its peak** — a third of a second is slow enough that a whole-screen brightening reads as a display adjusting. Sharpening the rise spends *none* of the safety margin, which is the part that is easy to get wrong: the 3 Hz threshold counts flashes per second and says nothing about edge time. What a short rise costs is **frames** — 0.15 s is nine at 60 Hz and four at 30, and four is where a ramp steps — so the flash now runs its own faster clock while the shimmer beside it stays at 30 Hz, and `StormFlashView` declares both numbers together because neither means anything alone.

**Its schedule is a hash, deliberately not the golden-ratio sequence the shimmer places its glints with, and the distinction generalises.** A Kronecker sequence is equidistributed but its *consecutive* terms are correlated by construction — each steps by the same irrational — so the gaps between successive strikes collapse into a short repeating cycle. Measured over four hundred slots, the golden version alternated 11.6 s and 17.9 s forever: a metronome, which is the one thing weather is not. SplitMix64's finalizer over the slot index decorrelates neighbours and gives 4.9–11.4 s gaps around an 8 s mean, still pure and seedless. **Low discrepancy is right for scattering points across a space and wrong for scheduling events along a line.**

**Reduce Motion, share cards and snapshots all get their behaviour from the frozen clock, with no second seam.** The first strike lands several seconds in, so a fixed `time` sits between strikes and the layer renders nothing at all — which is the right answer for a card, for a baseline, and for the one effect here anybody could be sensitive to.

**The lightning is what the thunder is scheduled against, and that direction is fixed.** Both read one clock, `SharedUI.WeatherClock.epoch` - a process-wide `static let` the surface shimmer already used - and the sound asks the picture where the next strike is via `StormFlashView.nextStrike(after:)`, which returns the strike's time and its `ThunderCue`. The dependency cannot run the other way: **sound is opt-in and off by default**, so a visual phased off audio playback would have nothing to read on most devices. This is also why the thunder is a **one-shot rather than a layer inside the ambient loop** - a 28 s loop against an ~8 s strike interval share no period, and the loop's phase is whatever moment the user turned sound on, so a baked-in thunder could match the *rate* of the flashes and never an individual one. `TankFeature` owns the scheduler: an `.onChange(of: \.isThunderAudible)` effect that walks the schedule, sleeps to `strike.time + ThunderCue.lag`, plays the cue, and repeats. It recomputes every wait against the live clock, so it cannot accumulate drift, and it never chases a strike already past, so a clock that jumped cannot replay a burst of missed ones.

**`ThunderCue.lag` is 0.25 s and is shared by all three cues.** Varying it per cue - a nearer strike sounding sooner - was the first design and is wrong *here* for a reason specific to this scene: every flash is drawn identically, so nothing on screen says a given strike was farther away, and a cue arriving a second late over an identical-looking flash reads as the sound being late rather than as distance. Character varies; timing stays tight. 0.25 s puts the cue just past the flash's peak (which lands at +0.15 s) while the light is still at ~83% of full, inside the ~200 ms window where eye and ear bind two events into one.

**Thunder follows the flash on every gate but one.** It is gated on the ambient bed's own predicate (sound on + scene visible + foregrounded), on `!reduceMotion` (the backdrop suppresses the whole weather layer there, so there is no flash to answer, and thunder with no lightning is worse than the silent lightning this replaced), and on the same `SurfaceShimmerView.depthFraction` the backdrop and the share cards use - read off the same keyframe the backdrop is rendering, so "is this a storm" is answered in one place rather than re-derived. The exception is a **completed tank**: the flash keeps going there (the finished-tank screen shares the active tank's backdrop instance) but the bed has already switched to the celebration loop, and thunder cracking over *"Tank complete!"* would trample the payoff. Thunder belongs to the journey's soundscape, and on that screen the soundscape has moved on.

The cost is a node and an emitter per visible drop, which is affordable only because the count is small — coverage lands near a dozen on a phone, and it is capped at 24 because unlike particles these are real allocations. The count still comes from the coverage rule every layer is priced by, at the rain's own coverage and priced per **column** (one drop plus every bubble it sheds over a fall). Bubbles are given a lifetime longer than the fall on purpose: the first one shed has to still be there when the drop lands, or the column visibly detaches from the surface.

**The strip also carries a field of froth, and it is a surcharge on the columns rather than a slice out of them.** Rain does not fall into still water — it churns the layer it lands in — so without this the band is a handful of discrete tracks hanging in clear water, which draws the drops correctly and the *water* not at all. The froth is the **same `.rainstrike` bubble** as the wakes, at the same size and tint, scattered across the strip by one ordinary emitter (it has no trail to leave, so it has no reason to be a node), keeping the kind's authored buoyant creep rather than going through the renderer's pace: churned water hangs, and froth flying past the tracks embedded in it is the failure that avoids. It is priced off the same coverage rule and the same measured bubble as the columns, so it follows the strip's depth and thins under Reduce Motion exactly as they do, and it is pre-rolled its maximum lifetime before the first frame — an emitter starts empty, and a band that fills over six seconds reads as the storm switching on. (The *maximum*, not the mean: the range spreads lifetimes ±15% around it, so stopping at the mean leaves the tail of the distribution short.) **The consequence is that the storm's strip is the densest thing in the catalog by area, deliberately**, which is a real deviation from the standard and is why the share lives in the renderer as a named number with a reason. It is not the lever for making the band busier or calmer as a whole — `rainCoverage` is, and that moves the tracks and the froth together. This one only changes the balance between them.

**The drops are pre-rolled too, and they cannot be pre-rolled the same way.** They start staggered through the fall by phase — the last of a dozen is almost at the bottom on frame one — so each has to open with the column it *would* have shed getting there, or the band's first impression is drops hanging in clear water with no wake above them: the one thing this layer exists to depict. But a single `advanceSimulationTime` will not do it. `targetNode` deposits a bubble at the emitter's position **at the moment of birth**, so advancing in one call with the drop already parked at its start piles the whole column onto that one point — a clump at the drop rather than a track behind it, which is exactly the failure the node-per-drop design was built to avoid. `preRollTrail` therefore *walks* the drop through its partial fall, re-running the same `step` closure the live action does and advancing the emitter between positions; the column comes out bunched near the drop and sparser toward the surface for free, because `descent` and `opacity` are doing the work they do live. The walk's resolution is one slice per bubble at minimum — below that two bubbles are born at the same position and the column beads into pairs, which is the "dotted line" failure the entry brake is capped to avoid, arriving from the other direction.

**It is one enum case rather than three optional knobs**, because the three are not separable: a bounded fall that spawned across the whole scene would be a band of particles hanging in mid-water. Two further details are load-bearing. **`kind` names the wake, not the thing that falls** — a kind used here must be something that stays put once shed, and a catalog test asserts it is near-stationary rather than trusting that, because a kind with real travel would stream away from the column instead of marking the path. And **coverage is held against the strip the band inks, not the whole scene** — without that correction a third-of-the-screen curtain would carry a full scene's worth of particles, which is a downpour by arithmetic accident. A second journey doing this is an accident until someone records why: the guard is an allowlist, not a ban.

**The standard density targets screen coverage rather than particle count.** Every kind, in every journey, inks over the same fraction of the screen, about 0.5%; `TankParticleDriver.standardCoverage` is the dial.

**And that density is there on the first frame, because the field is pre-rolled.** An `SKEmitterNode` starts *empty* and fills over one particle lifetime, and the lifetimes here are long by design: 22 s for `.driftingCreatures` (25.5 s counting its range), 11 s for `.marineSnow`, `.duckweed` and `.salpChain`. So every water screen in the app used to open at a fraction of the density the renderer had just solved for and thicken for the next half minute — which reads as the scene switching on rather than as water you swam into. `TankParticleDriver.preRollIfNeeded` runs a freshly-built field forward by its **maximum** lifetime (the mean plus half the range, so every particle that could still be alive has been born) before its first frame.

**It is worst exactly where it is most visible, which is why this is not a polish item.** The empty tank is the one screen with no creature to look at, and it draws the longest-lived kind in the catalog: on the App Store deck's own capture it arrived at roughly a third of its intended density, because a screenshot is taken seconds after launch and the field wanted twenty-five. The pre-roll happens at the **end** of the tick rather than at emitter creation, and that ordering is load-bearing: the factory's birth rate is a placeholder, and the standard's density and pace are what land the real values for this scene's size. Pre-rolling before them would bake a field at the wrong density and the wrong pace and then leave it to decay into the right one — a slower version of the same bug. The `RainCurtain`'s froth already did this for itself, and its drops need a walked variant of it (above); the ambient field simply needed the plain move.

**A resize re-rolls, and that half is easy to miss.** `particlePositionRange` decides where a particle is *born*, so widening the scene leaves everything already simulated sitting in the old, smaller box while the newly exposed margins fill over a whole lifetime — the same artifact again, on a rotation or an iPad Split View drag. `shouldPreRoll` therefore re-arms when the spawn box has **settled** at a size the field wasn't built for: equal to last tick's and different from the one it was rolled at. Settling rather than a size delta is what bounds a continuous drag to a single roll, since a drag never presents the same bounds on two consecutive frames. Re-rolling cannot double the field — advancing a full max lifetime retires every particle that was already alive — and the cost is bounded by the same `boundedArea` cap the density uses, so it is a few thousand simulated births once per settled size, not per frame.

**The comparison is exact, so a particle layer that moves has to keep a whole-pixel size.** Each edge of a view is rounded onto the pixel grid, so a `SpriteView` whose size falls between pixels is drawn a pixel wider or narrower depending on where it sits. One that stays put never notices. One that moves presents a new settled size every few frames and re-rolls on each, so its field regenerates several times a second, and the rain curtain's rebuild debounce has the same exposure. The paywall carousel's cells hit exactly this on 2x screens and are rounded to whole pixels for it (Features §3.16); anything else that moves a particle layer needs the same.

**A field that drifts is born past the screen, by the distance it drifts in a life.** Born only on screen, every particle moves away from the edge it drifts from and nothing comes in across it, so that side empties: the empty tank's creatures cross a phone and more in a life, and left the right third of the screen bare and the rest at about a third of the standard. The spawn box is the scene grown by that drift on both sides (both, so the emitter stays at the scene's centre, clear of the view's culling), and the birth rate is raised by the box's area over the scene's, so the scene still carries the standard. Every other kind drifts less, and sat at 77% to 100% of it before.

Coverage, not count, because rendered particle size spans more than 4x (3.6pt for `.marineSnow` up to 27.2pt for `.eyeshine`): equal counts would put the eye pairs at ~70% of the screen while the snow sat at 1%. So a big silhouette earns proportionally fewer particles, automatically. This is the same rule the catalog used to ask authors to apply by hand — *tune relative to maple-fall, bigger particles take proportionally less* — with the hand taken out of it.

**A tank drawn smaller than the one it pictures draws that tank's water seen smaller.** Coverage alone cannot serve a tank that small: the density is a share of the area while a particle keeps its size, so the paywall walk page's 112 pt tank priced to under one particle and its water stood empty. `CreatureCarouselTank`'s `waterSide` names the tank it pictures, the companion's carousel tank, and the particle scene is laid out at that size and drawn scaled into the view (`TankBackgroundView`'s `particleScale`), so the count, size and pace the driver lands are that tank's, and on screen each particle is that much smaller and slower. A floor keeps three particles lit there (`minimumMarks`), counted as the widget counts its four (§7). Every full-size surface leaves both alone.

**The area each kind inks over is measured, not assumed.** The driver reads the texture's mean alpha and scales by its footprint, because these are silhouettes on a shared 32pt canvas and the fraction filled is not something you can eyeball: a tomoe swirl and a pair of caiman eyes occupy the same box and nothing like the same ink. Sizing off the bounding box would have handed `blackwater-night` — the sparsest, most deliberate scene in the app — the smallest particle count in it for the wrong reason.

**Ink is the better proxy, not a perfect one, and the same journey is where it shows.** An eye pair is the widest silhouette shipped and one of the *lightest*: two narrow lenses with empty canvas between them, so ink scores it small and the coverage rule grants plenty. On screen those are the highest-contrast particles in the catalog sitting on the darkest water in it, and a field of them reads as fairy lights where a handful reads as something watching. Contrast against the backdrop is not knowable inside the emitter factory — the same texture is calm on grey water and loud on black — so there is no measurement that fixes this. It was a 0.81 trim on that one journey; with that journey's first stage now the standard, the correction sits inside the standard and every scene carries it.

**Why coverage and not the two numbers you would reach for first.** `births/s` and `on-screen count` cannot both be unified: they are tied by `on-screen = births/s × lifetime`, lifetime is a per-kind property spanning 2.2s to 11s, so pinning either forces the other to vary by that same 5x. And neither is what the eye reads. The old per-journey intensity ramps were rates, and a rate says nothing on its own — `dragon-gate` held one of the catalog's highest birth rates and its second-lowest particle count, because whitewater lives 2.2s. Two journeys on the same authored intensity could differ fifty-fold on screen.

Keep the lobe / sharpness / notch-depth / streak constants **named** and hoisted into `ShapeMetrics`: they need tuning on-device against the actual rendered size (~17.6pt for leaves at scale 0.55, ~14.4pt for petals at 0.45), and a magic number inside a `CGPath` builder is not tunable in practice. `ShapeMetrics` sits *outside* the `@MainActor` factory deliberately — they are immutable `Sendable` numbers, and referencing actor-isolated statics from inside another static's lazily-run initializer is exactly what Swift 6 strict concurrency objects to.

**Three emitter properties are used for the first time by these kinds.** `particleRotationRange` / `particleRotationSpeed` appear nowhere in the pre-Satoyama codebase — tumbling is what makes a falling leaf read as a leaf rather than a falling dot, so `.petals` and `.leaves` set both. `particleAlphaSequence` replaces the linear `particleAlphaSpeed` fade for `.fireflies`, because the existing kinds pop a particle in at full brightness and a firefly has to fade **in** as well as out.

And **`particleAction`** — an arbitrary `SKAction` run on *every particle* — is what `.baitfish` is built on: a looping, eased tail-beat, so a school weaves instead of sliding. Two things about it are worth knowing before reaching for it again. The action is **per emitter, not per particle**, so every fish runs the identical beat; the school desynchronises anyway because particles are born at staggered times and the action starts at birth, which means **the phase spread is a free consequence of the birth rate** and no randomisation is available or needed. And the beat's net rotation over one cycle must be **zero** (`+a, −2a, +a`) or the particles slowly spin rather than weave.

**Heading has to be baked into the texture.** `SKEmitterNode` never orients a particle to its velocity, so `.baitfish` faces left in its silhouette, emits leftward, *and* drifts leftward — Flip any one of the three and the school swims backwards. Same reason `.whitewater` is drawn bulb-down.

**The emitter factory was duplicated; Satoyama folded it into one source.** `Sources/CreatureSimulation/ParticleEmitters.swift` and `Sources/TankBackground/AmbientEmitterConfig.swift` were verbatim copies of one another, and the second one's header required every change to be mirrored by hand. That held for six kinds and stopped being reasonable at eleven — four new kinds would have meant eight `configure` functions and two copies of each new procedural texture, with the copies free to drift in every value nobody happens to check. Both files are gone; the single **`SharedUI.ParticleEmitterFactory`** replaces them. `SharedUI` is the only target below both `CreatureSimulation` and `TankBackground` that can hold view-layer code — `Models` is the bottom of the DAG and stays free of UIKit and SpriteKit.

**The factory is built for the watch as well, through `ProceduralImage`, and the trap on the way is worth knowing.** SpriteKit *is* available on watchOS but `UIGraphicsImageRenderer` is not, even though UIKit imports there, so a `#if canImport(SpriteKit)` guard compiled the file into the watch and failed on every procedural texture. It was `#if os(iOS)` for that reason, compiled out of the watch entirely, until the watch glance began drawing a still frame of the tank's particles (§7). Every texture now draws through `ProceduralImage`, the same renderer call on iOS and UIKit's bitmap context on watchOS, and the file is `#if os(iOS) || os(watchOS)`, as `StaticParticleField` is. Nothing on the wrist runs an emitter; one is built there only to be read. **When adding an iOS-only file to `SharedUI`, copy `SharingService`'s `#if os(iOS)`, not a capability check.**

**`TankParticleDriver` is the one per-tick driver** (the standard's density and pace, spawn-box normalisation, the pre-roll), and it is worth knowing which renderer does what — **the creature scene draws no ambient journey particles at all.** It uses the factory for two one-shot `.bubbles` bursts (the stage-transition flourish and the double-tap gag) and for the one *creature-owned* layer, the electric eel's aura (below); the journey's ambient field is entirely `TankBackground`'s. That is also why `dragon-gate`'s mid-journey kind switch works with no new machinery: `TankParticleDriver` already caches its emitter against the last-seen kind and rebuilds on change, one allocation at the keyframe boundary.

**Opt-in far-plane depth layer.** `showsDepthLayer` draws the large, soft, low-alpha additive depth blobs (the "huge bubble" behind the fish) — a **faithful copy** of the creature scene's far-plane, reimplemented in `TankParticleScene` because `TankBackground` can't import `CreatureSimulation` (any change to the tank's far-plane look must be mirrored here). It's off by default so the active/completed tank keeps getting its far-plane from the creature scene and never doubles it; the only opter-in today is **onboarding** (a creature-less screen that wants the same depth cue). The blobs share the `pixfinTankParticlesEnabled` snapshot seam (absent from baselines, like the particles) and are **suppressed whenever the scene has light rays** (`lightRays != nil`): rays and blobs both convey depth, so stacking them reads busy — a ray scene shows only its shafts.

Being store-less and SwiftUI-hostable, the **same** backdrop now renders behind many screens — this is why the water scene "affected many screens":

| Surface | How it mounts the scene |
|---|---|
| Active tank | `TankBackgroundView(keyframe: simulation.activeKeyframe)` behind the creature — mounted by `TankView`, not by the phase content (see below) |
| Completed tank | the **same instance** as the active tank, plus a `TankAuraView` celebration overlay layered on top of the creature |
| Gallery (tab) | the ad-hoc **"Open Water"** scene (below) — `GalleryBackground` mounts it as the `ScrollView`'s `.background`, behind the whole roster |
| Encyclopedia (list) | the ad-hoc **"Kelp Garden"** scene (below) — `EncyclopediaBackground` mounts it as the `ScrollView`'s `.background`, behind the species catalog |
| Onboarding (all pages) | One backdrop, owned by the tour's shell rather than by its pages (`OnboardingBackdrop`): **Still Water** until the reader has a companion, then `TankBackgroundView(journey:, progress: 0, showsDepthLayer: true)` for the journey that creature's carousel tank was drawn in. `progress: 0` picks a just-started tank's keyframe, and the depth blob drops out on any journey with rays. The chrome follows the water through `sceneOverlayBackdrop(brightInLightMode:)`, so it is white over Still Water in both appearances |
| New-tank flow (theme / journey / species / naming pickers) | `NewTankFlowBackground` - a ThemePicker-local `TankBackgroundView(journey:, progress: 0.6)` wrapper - as each screen's `.background`. Its `journey` is **optional**: `nil` draws Still Water, which is what the theme step shows until a theme is picked (Features §3.8). Every later step has a biome in hand, so each keeps its water and the flow still reads as one continuous journey |
| Paywall | `PaywallBackdrop` — `TankBackgroundView(journey: tropical-reef-swim, progress: 0.6)` masked over an opaque floor, full-screen behind the sheet (richest behind the hero, eased over the dense copy for legibility) |
| Creature carousel (the tour's companion page, the new-tank gate's paywall) | one `TankBackgroundView(palette:…)` per cell, over a journey from that creature's own biome at progress 0.6, with the particle speed trimmed to a third (Features §3.16). A fixed pool of cells recycled as the row moves - five on a phone, six on an iPad - so the page never holds more particle scenes than that |
| Share cards (rendered, not on screen) | **`ShareWaterBackdrop`** — *not* `TankBackgroundView`. A card is rendered by `ImageRenderer`, which cannot capture the Metal particle layer, so the card draws the gradient and rays directly and substitutes a still `StaticParticleField` for the emitters. It follows the app's appearance (injected, since `ImageRenderer` inherits no trait) and adapts its *ink* rather than its water (§3.1.2) |
| Home-screen widget and the watch glance | **`GlanceWaterBackdrop`** - *not* `TankBackgroundView`, for the share cards' reason: WidgetKit renders a still, and the wrist draws the same still from the same snapshot. The same still pieces, but pinned to the journey's dark palette under white type, and Still Water with no tank (§7) |

(The Encyclopedia *species detail* screen keeps a plain background - only the list gets the scene. Settings / the Progress tab / the walk-reminders sheet / Feedback have no water scene.)

**The active and completed tanks share ONE scene layer, and that is load-bearing.** `TankView.body` mounts the backdrop + creature as a sibling of the phase switch, keyed `.id(tank.id)` - not once inside each phase's content, which is where it used to live. Separate `case` branches of a `switch` carry distinct SwiftUI structural identity, so mounting it per phase meant the active → completed flip destroyed the subtree and **both** `@State` scene objects inside it: the creature scene and the backdrop's own particle field. That teardown lands in the same frame the final step delivery sets the stage transition (the whole progression cascade is one synchronous store turn), so the old scene never got a frame in which to draw the completion bloom, and its replacement - with no record of the stage it was leaving - took the instant sprite swap and parked a fresh node at the scene origin for the rest of the freeze window. The celebration was lost on the *default* completion path. Keying on the tank's id rather than on "is there a tank" is equally deliberate: the scene must reset for a **different** tank, and `currentTank` never goes nil on the way there (a new tank replaces the old one in place), so a plain non-nil check would carry the previous creature's node, swim clock and far-plane phase into it. Re-nesting this into the phase branches reintroduces the lost bloom silently.

**Nothing SpriteKit goes under a `clipShape` whose path moves.** SwiftUI clips what it draws itself by any path, and a `SpriteView` by a still one, but a `SpriteView` under a path that changes every frame keeps a cut of its own that follows nothing: in the commit page's rising water (Features §3.10) the companion showed its tentacles above the surface and lost its stalk below a line that stayed put until the tank was full, and the tank's particles were sliced the same way. So a moving clip is handed in as a value (`SharedUI.SceneClip`): `TankBackgroundView` clips its SwiftUI layers with it and masks its particle layer's view to it with a Core Animation mask, and `CreatureShowcaseView` masks its scene's view the same way.

**Over-water chrome — the `SharedUI` helpers.** Because chrome now sits *over* the water, `SharedUI/LiquidGlass.swift` carries a family of over-water helpers beyond the base glass ones (Stack §3.0):

- **`glassButtonStyle(tint:)`** - the translucent glass capsule CTA used on every water scene (onboarding, completion, all four pickers, and every primary control on the paywall). Untinted it is clear glass, which is right for a control that should sit *in* the scene. **Pass a `tint` for one that has to out-compete it** - a colour **wash behind the clear glass**, the same composition the species picker's rows use and at the same strength (`Species.rowTintOpacity`, 0.5): the capsule still passes the water through and still refracts, and it carries the colour. The Reduce-Transparency / snapshot fallback is that wash over the opaque panel, so it approximates the live composite rather than inventing a second, more saturated look. It had an `outline` too, a stroke for a clear capsule on a glass card rather than on water; its one user was the paywall's offer of the monthly plan, which the special offer replaced in 3.0.0 (Features §3.16), so it went with it.

  **The label stays scene-adaptive whether or not the capsule is tinted, and forcing white on the tinted one is the tempting wrong answer.** Measured against the paywall's own backdrop, white text on this wash is **2.51:1** in Light where the adaptive label is **6.79:1** — and the relationship runs the way that implies: white gets *worse* the more transparent the capsule becomes (4.02:1 at full strength, 2.51:1 at 0.5), while the adaptive label gets better. A translucent capsule wants adaptive text, not a stronger tint. Both appearances clear 4.5:1 live (6.79 Light / 7.57 Dark) and in the fallback (8.02 / 8.18). **So do not raise the wash to make a label whiter** — that is the one edit this measurement exists to refuse.

  **The rule is one sentence: every control that moves a screen forward is tinted.** That is the paywall's pinned purchase CTA, the guided flow's Continue button and the special offer's one button, onboarding's Next / Continue / Allow / Done, the completed tank's "Start a new tank", and each of the new-tank flow's four steps. A clear capsule takes its colour from what is behind it, and behind every one of these is the water, so the control a screen exists to collect a tap on ended up with no colour of its own. *(This supersedes an earlier, narrower reading that scoped the tint to the paywall on the grounds that it alone is commercial. The screens differ in what they are for; they do not differ in needing their one forward control to be findable.)*

  **Tint is the only cue a forward control gets**: the attention pulse that made some of them urgent as well as findable is gone (Stack §3.1.1).

  **No control carries a carve-out any more.** The paywall's transaction-abandonment offer took an accent outline and a white wash in place of the accent, because it sat directly above the tinted purchase button and two filled blue capsules one above the other read as a wall of blue; it went in 3.0.0, and the special offer that replaced it is a screen of its own with one button. **Onboarding's "Open Health" was the other carve-out, and is tinted now.** It stayed clear on the argument that it routes *out of the app* to reverse a permission already declined, beside an equally valid "Not now", and that the accent on one of two equal choices is pressure - with tint to earn its way on only on evidence the recovery route was being missed. The evidence came: 22 of the first 60 real users finished the tour without readable steps, and 5 of them ever fixed it. So both Open Health buttons - on the blocked Health page and on the plan page - take the tint, and "Not now" stays beside each as a plain text button (Features §3.10). The reminders page's "Open Settings", offered when notifications were declined before the tour, is tinted the same way, with its own "Not now". None is pulsed. **The walk-reminders card's "Open Settings" is not a carve-out**, though it does the same job: that sheet is not over water, and its button takes `glassProminentButtonStyle()` like the "Allow" it replaces, with no second choice beside it to weigh it against (Features §3.15).

  **Reach for the tint rather than `glassProminentButtonStyle()` over a water scene.** The paywall's purchase CTA was untinted and near-invisible — clear glass takes its colour from what is behind it, and behind that button is the pale turquoise reef, so the one control in the product that has to out-compete everything around it had no figure against its ground. `.glassProminent` was the obvious fix and is the wrong one: it is Apple's **filled** prominent variant and renders as a solid accent capsule with a faint sheen, which stands out by ceasing to be glass. `Glass.tint` was the second attempt and lands close enough to that filled look for the same objection to apply, which is why the tint is a wash behind the glass rather than applied to it. Glass is the thing worth keeping on a screen whose entire surface is a live water scene. `glassProminentButtonStyle()` remains correct on the non-over-water screens (Feedback / Progress / WalkReminders / Watch), where there is no scene to preserve.

  **Where two tinted controls would stack, only the outer one takes the tint** - the rule the retired monthly offer was drawn under, and the one to apply if a screen ever needs a second forward control again.
- **`sceneOverlayForegroundStyle(secondary:)`** — text/icon color over the water: white on live glass, **dark** in Light mode when the scene is bright-in-Light, adaptive over the opaque snapshot / Reduce-Transparency fallback.
- **`sceneOverlayNavigationBarStyle()`** — the matching nav-bar title + back-chevron color for the pushed pickers.

  **It applies `toolbarColorScheme` unconditionally, carrying "the system's own chrome" as `nil` rather than as a skipped modifier - and that is a scar, not a style preference.** It shipped as `if live && !(light && bright) { content.toolbarColorScheme(.dark, …) } else { content }`, which is a `_ConditionalContent`: flipping the branch gives **everything the screen root wraps** a new structural identity, so SwiftUI tears the subtree down and rebuilds it. This modifier sits at the root of all four new-tank-flow steps, above a `ScrollView`, over a journey that *changes as the user selects* - and Deep Sea's `deep-sea-descent` is the only one of the five themes' default scenes that is not bright-in-Light. So in Light mode, tapping the **last** card, and only the last card, rebuilt the screen and threw the scrolled-down list back to the top under the user's thumb. The scene step has the same shape (`moonlit-reef`, `firefly-dusk`, `blackwater-night` and `night-lilies` each cross the line inside their own theme). `toolbarColorScheme` takes a `ColorScheme?` precisely so the default is expressible as a value; `SceneOverlay.navigationBarColorScheme(liveGlass:colorScheme:backdropIsBrightInLight:)` owns that decision and `SceneOverlayNavigationBarTests` pins it. **The general rule: a modifier whose "off" state is *not applying it* re-identifies its whole subtree every time it toggles - reach for the API's own optional/`.automatic` value instead.**
- **`sceneOverlayBackdrop(journeyID:)` / `sceneOverlayBackdrop(brightInLightMode:)`** — declares the scene's Light-mode brightness so descendants pick the right text color. `SceneOverlay.brightInLightJourneyIDs` (`freshwater-drift`, `quiet-pond`, `tropical-reef-swim`, `sunset-reef`, Satoyama's `dragon-gate`, `petal-raft`, `maple-fall` and `snow-viewing`, plus Amazon's `flooded-forest` and `river-storm`) is the single source of that decision; the `brightInLightMode:` overload is for standalone scenes with no journey id. **The three night scenes are deliberately absent** — `firefly-dusk`, `blackwater-night` and `night-lilies`. Measured at the top stop in Light appearance they open at V77, V58 and V68 against V85+ for everything in the set, so all three keep white chrome; putting dark text on deep purple or near-black water is the failure this list exists to prevent, and a test makes that edit fail.

**The "Still Water" scene - the app's "nothing chosen yet" water.** A dedicated, theme-neutral scene over the `Scene.StillWater.Stop1…4` gradient - a **saturated aquarium teal deepening to blue, vivid in both appearances** - painted with `.driftingCreatures`. It is deliberately **none** of the seventeen journeys, so it needs no journey/registry entry: every screen that paints it is one where no biome has been picked, so there is no water that would be honest to show and a journey's would be showing a scene the user has not chosen.

**It is a view rather than four loose arguments, because four surfaces paint it.** `TankBackground.StillWaterBackground` composes the palette and the particle config in one place, and `StillWaterScene` carries the one value a caller may need without rendering it - **`isBrightInLightMode` (false)**, which is what a surface hands `sceneOverlayBackdrop(brightInLightMode:)` when it has no journey id to ask about. The four: **the onboarding tour, on every page until the reader has a companion** (Features §3.10), **the theme step of the new-tank flow before a theme is picked** (Features §3.8), and **the App Store deck's glance-showcase frame**. It began as the empty tank's and outlived it - the Tank tab with no tank is the theme step now - which is exactly why the definition is shared rather than copied per call site.

**Both halves of the palette were changed together, and they depend on each other.** The gradient used to be a pale wash: **7–27% saturation in Light** against 74–82% in Dark, which made the one screen with nothing on it also the one screen with no colour in it, and it is why the scene declared `sceneOverlayBackdrop(brightInLightMode: true)` - the chrome had to flip to dark text to survive a near-white background. Being saturated in *both* appearances is what lets a single pale creature silhouette read on either, so `particleColor` never has to become appearance-aware, and the chrome now stays white throughout.

The particles were `.bubbles`, which said nothing about what the app is for on the one screen where a new user has no creature to look at. `.driftingCreatures` is a fish, a jellyfish and an octopus in silhouette, **drifting laterally** rather than rising or falling — the only layer in the app that is animals crossing the frame rather than matter obeying gravity. They are also the longest-lived particles in the catalog (~22s), because they have a whole screen to cross.

**Gallery "Open Water" scene.** The Gallery tab (`GalleryBackground`, mounted as the `ScrollView` `.background`) renders its own dedicated ad-hoc scene over a new `Scene.OpenWater.Stop1…4` gradient — a clean, theme-neutral ocean blue (pale sunlit blue in Light, deep ocean navy in Dark), so it follows system luminance and declares `sceneOverlayBackdrop(brightInLightMode: true)` too. It is theme-neutral **on purpose**: the gallery holds matured creatures from every theme (each cell already carries its own biome tint), so the backdrop belongs to no single biome — a neutral blue lets the cells sit on top without competing. It draws **`.bubbles`** at the particle standard plus a soft `.twilight` light shaft, and is deliberately **none** of the seventeen journeys (no registry entry). The gallery's chrome over it is all translucent **clear** Liquid Glass matching the new-tank pickers: the lifetime-stat pills (`glassSurface(clear: true)`), the creature tiles (clear glass + the theme gradient at `opacity(0.5)` so the scene reads through while the biome tint remains), the free-cap lock overlay, and the "Browse all species" row — with all captions on the `sceneOverlay*` text helpers.

**Encyclopedia "Kelp Garden" scene.** The Encyclopedia list (`EncyclopediaBackground`, mounted as the `ScrollView` `.background`) renders its own dedicated ad-hoc scene over a new `Scene.KelpGarden.Stop1…4` gradient — a sunlit green water column (pale jade in Light, deep kelp in Dark), so it follows system luminance and declares `sceneOverlayBackdrop(brightInLightMode: true)` too. It is deliberately **green** — a hue the ocean scene family (Still Water teal, Open Water blue, the eight blue/teal/gold/indigo marine journeys) lacks — so the reference/field-guide surface reads as its own place; and theme-neutral **on purpose**, since the catalog lists species from every biome so the backdrop belongs to none. *(Satoyama's moss theme gradient and `dragon-gate`'s green water arrived after this scene and are the only other greens in the app; Kelp Garden stays a distinct sunlit jade, and being theme-neutral is exactly why it is not repointed at the new theme.)* It draws **`.bubbles`** at the particle standard, as Open Water does, plus a soft `.twilight` light shaft, and is deliberately **none** of the seventeen journeys (no registry entry). Its species + locked-section cards are translucent **clear** Liquid Glass (`glassSurface(clear: true)`) matching the "Choose a theme" pickers, with all captions on the `sceneOverlay*` text helpers; the pushed *species detail* screen keeps a plain background (list-only scope).

**No control pulses.** A softly breathing ring behind a CTA, the completion aura's rim reused as a "tap me" cue (`SharedUI/AttentionPulse.swift`, now only in git history), once rang every forward button in the app: the completed tank's "Start a new tank", each step of the new-tank flow (Features §3.8), and onboarding's Next, Continue and Done (Features §3.10). It narrowed to where to begin, the empty tank's "Create your first tank" and the paywall's purchase button, and went with its last caller when that button took Brainrot's plain *"Continue"* (Features §3.16). **Before bringing one back: a ring earns its place by being rare.** A run of screens each ringing its one button turns a cue into a drumbeat, and a control that is already the only thing on the screen is not one anybody needs pointing at. Tint is what makes a forward control findable against the water (Stack §3.0).

### 3.1.2 Water on the share cards (`ShareWaterBackdrop` + `StaticParticleField`)

The share cards (Features §3.9) used to paint `ThemeBackdrop` — a flat biome gradient — so a card shared from a Satoyama tank on `petal-raft` looked nothing like the pink water the user had been watching for a week. They now draw the tank's **own journey scene**, which needed three things solved.

**1. Metal does not render offscreen, and that is the whole problem.** `SharingService.renderImage` uses `ImageRenderer`; the live particle field is `SpriteView` → `SKEmitterNode`. Layering the real `TankBackgroundView` behind a card would produce gradient + light rays and a **blank** particle layer — the water without the thing that makes it read as water. So the card draws:

| Layer | On the card |
|---|---|
| Gradient (`TankWaterGradient`) | the real one — pure SwiftUI |
| Light rays (`LightRaysView`) | the real one — pure `Canvas` |
| Ambient particles | **`StaticParticleField`** — a still `Canvas` reading of the same emitters |
| Far-plane depth blobs | not drawn (SpriteKit, and the card has a creature already) |

**`StaticParticleField` is a still frame, not a look-alike.** Every input is read back off the real emitter (`ParticleEmitterFactory.make(kind:)`) rather than re-authored: texture, tint, scale and its range, the alpha ramp or `SKKeyframeSequence`, the rotation range, the blend mode. The count comes from the **same coverage rule** the live driver solves — `coverage × boundedArea ÷ inkArea` — priced off the same measured ink, so a card is as busy as the screen it depicts. Change a kind's authored look and the card follows without being touched.

**The ink measurement moved into `ParticleEmitterFactory` so both renderers share one implementation**; `TankParticleDriver` now delegates to it and keeps only its per-kind averaging cache. The *standard's constants* could not move (they live in `TankBackground`, which depends on `SharedUI`), so they are restated in `StaticParticleMetrics` and **`StaticParticleParityTests` asserts the two sets are equal** — a restated constant is a constant free to drift, and the drift would be invisible: the card would keep rendering, just at a density that no longer matched the tank.

**Three things it deliberately does not do.** It does not animate — so **Reduce Motion has no bearing on it**, because the setting exists to suppress vection and a photograph has none; thinning the field there would only make the card worse for the people who set it. It does not use a system RNG — the scatter is seeded off the journey id via FNV-1a (never `hashValue`, which Swift seeds per process), so a card is reproducible across the app and a snapshot run. And it does not reuse the live rain: `river-storm`'s `.fallingBand` is a pool of real `SKNode`s, so the card draws its own still reading — drops through the band with the wake each has already shed, bunched near the drop and thinning toward the surface (a photograph of a decelerating drop), plus the froth, priced off `RainCurtain`'s own column budget.

**2. The card cannot resolve a journey.** Cards live in `SharedUI`; `JourneyRepository` lives in `AppDependencies`, and neither depends on the other. So the *feature firing the share* resolves the scene and packs it into the payload as a `Models.JourneyScene` (journey id + keyframe + progress) — the same shape the payload already uses for budgets and segment counts, and for the same reason: **the card draws, it never derives.** `JourneyRepository.scene(journeyID:theme:progress:)` is the one resolver; it falls back to the theme's default journey on a miss, exactly as every render path does.

The two card kinds read progress differently, and the difference is the point: an **active** tank's card takes the journey at its own steps fraction (mid-journey water, matching the screen), while an **archived** creature's takes the **terminal** keyframe — the water it matured in, never the one it hatched in. The scrubber's stage and the scene are independent axes.

**3. Contrast, which was the hard part, and where the first cut was wrong.** That cut pinned the dark stops, as `ThemeBackdrop` does, because every card label was hardcoded white. It reads perfectly and it defeats the whole point: a Light-mode `maple-fall` tank is pale gold water, and it shared as a dark brown card. **The water must follow the appearance; the ink adapts instead.** Three findings, in the order they bite:

- **`ImageRenderer` inherits no trait from the screen.** Unpinned, a card silently renders Light for a Dark-mode user. `SharingService.renderImage` takes a `colorScheme` and resolves it from the key window — which also picks up the in-app Appearance override, since that lands as a `preferredColorScheme` at the window root.
- **The tank's own rule doesn't transfer, and the counter-example is concrete.** Borrowing `SceneOverlay.isBrightInLightMode(journeyID:)` was the second cut. The two surfaces put text in different places: the tank's chrome sits on glass capsules in the top band, while a card writes bare text down most of the gradient. `moonlit-reef` is classified dark, so the rule picks white — and white on its **Light** Stop1 is 2.31:1. `ShareCardInk` therefore *measures* the palette it is about to draw and picks the ink with the better worst case over the top three stops.
- **Neither ink clears 4.5:1 alone**, because a gradient's mid-tones are mid-tone for both: the best either manages on `moonlit-reef` in Light is 2.70:1. So the ink is paired with a **0.25 wash in its own direction**, masked to the bands that carry text and absent across the middle where the creature is. That pairing reaches **4.75:1 worst for bare text and 4.98:1 for the bar rows**, across all seventeen journeys in both appearances — and it has the property that matters here: a bright scene takes a *white* wash, so the darkening this section exists to remove cannot return through it. `ShareWaterBackdropContrastTests` holds both floors, and records the one exemption — the **wordmark**, a logotype (WCAG 1.4.3), worst at 3.27:1 on `moonlit-reef` in Light.

**4. Density: the card carries twice the live coverage, on purpose.** Matching the standard exactly is numerically faithful and looks sparse, because **motion is most of what makes the live field register** — a drifting petal draws the eye far more than the same petal parked, and a still frame throws that half of the signal away. `StaticParticleMetrics.stillFrameDensityScale` scales the standard by one number, so a big silhouette still earns fewer particles, and `StaticParticleParityTests` still holds the standard itself equal to the live one. Both glances, the home-screen widget and the watch, draw their stills at the same number (§7).

**`scene` is optional, and the `nil` path is a real degradation rather than a placeholder**: an archived record whose journey left the catalog still shares, as the flat `ThemeBackdrop` the cards drew before.

### 3.2 Animation discipline
- Marine creatures: sine-wave body curvature for fish; tentacle-undulation for octopus/squid; bell-pulse for jellyfish; upright drift with dorsal-fin flutter for seahorse. ~10-12fps simulation tick (lower than render rate, smoother visually)
- Plants: keyframe stages with interpolated transitions
- Water: shader-based ripple via `SKShader`
- Avoid `CADisplayLink` — let SpriteKit own the render loop

### 3.3 Localization

- **Format:** String Catalog files (`.xcstrings`) — Xcode 15+ format. iOS 26 minimum means no legacy `.strings` / `.stringsdict` fallback is needed; we use String Catalogs exclusively.
- **Global catalogs at the iOS app target** (under `App/Localization/`):
  - `Localizable.xcstrings` — chrome, navigation, error messages, and any string used by more than one feature
  - `InfoPlist.xcstrings` — Info.plist permission descriptions, app display name, all `NS*UsageDescription` strings (HealthKit + Notifications)
- **Per-feature catalogs live inside their feature target as `Sources/<Feature>/Resources/Localizable.xcstrings`** (every feature target owns a file with the same name — they don't conflict because each is namespaced by its target's `Bundle.module`). Each feature target declares its catalog as a `.process` resource in `Package.swift`. Default to the global catalog at the app target level until a feature's strings clearly belong to it alone. Naming the file `Localizable.xcstrings` matches SwiftUI's default `tableName: nil` lookup, so call sites can stay terse: `Text("Some.Key", bundle: .module)` works without a `tableName:` argument.
- All user-facing strings flow through `String(localized:)` (Swift) or `LocalizedStringKey` (SwiftUI) — Xcode auto-extracts keys into the catalog on each build
- **Pluralization handled natively** by String Catalog plural variations (e.g., "1 creature" vs "2 creatures"). No `.stringsdict` files.
- **Shipping languages:** English (en-US, the development region), German (de), Spanish (es), French (fr), Italian (it), Portuguese (pt), Japanese (ja), Simplified Chinese (zh-Hans) and Traditional Chinese (zh-Hant). Other locales fall back to English automatically with no rating penalty. Every code is registered in the Xcode project's `knownRegions`; without that the app doesn't advertise the language and the catalogs never surface. Users pick a per-app language through iOS's own Preferred Language picker, reached from Settings → Appearance → Language (Features §3.21).
  - **Spanish, French and Portuguese each cover their whole language on one catalog.** Region sub-tags fall back within a language, so an `es-MX`, `es-419` or `es-AR` device resolves to `es`, `fr-CA` to `fr`, and both `pt-BR` and `pt-PT` to `pt` — no per-region work, and none of the script-level split the two Chinese catalogs need (below). Spanish is written in neutral, informal-`tú` register (Apple's own for the locale), avoiding regionalisms so one catalog reads naturally in both Spain and Latin America. Where Apple's own terminology splits across the Atlantic, it follows the `es` reference: Settings is **Ajustes** (not the es-419 *Configuración*), which also matters because it is a tab-bar label with no room to spare.
  - **`pt` is Brazilian Portuguese, and that is the deliberate reading of the bare code.** Apple's own `pt` localization is Brazilian (Portugal is the one that carries the region tag, `pt-PT`), so the unmarked code is not a neutral mid-Atlantic register — it is the Brazilian one, which is also the market that triggered the locale and outweighs Portugal roughly ten to one. So the copy commits: **você** rather than *tu*, **Ajustes** for Settings (matching Apple's pt-BR, not Portugal's *Definições*), *tela de início*, *aplicativo*-side vocabulary. A `pt-PT` device still resolves here rather than falling through to English, which is the point — slightly foreign-reading Portuguese beats no Portuguese. Split out a `pt-PT` catalog only if Portugal ever becomes a market worth its own copy; nothing about this choice blocks that.
  - **Portuguese is the first locale whose possessive is gender-marked, and the tank-completion line is restructured for it.** English "Your %@", Spanish "Tu %@" and French "Votre %@" are all invariant, so every language up to now could put the determiner in the format string and interpolate a species name of any gender. "Seu/sua" cannot — the v1 roster mixes masculine (*polvo*, *peixe-palhaço*) with feminine (*água-viva*, *lula-gigante*, *moreia*), so an invariant "Seu %@" is wrong for a third of it. The fix keeps one format string and moves the determiner onto the noun it agrees with: the `pt` `Tank.Completion.Subtitle` is **"%@ atingiu a maturidade plena."** and each `pt` `Tank.Species.<id>` carries its own article (*"Sua água-viva"*, *"Seu polvo"*). Safe because `Tank.Species.<id>` is read at exactly one call site, feeding exactly that subtitle. **This is a per-language shape, not a schema change** — the five locales with an invariant determiner keep it in the format string, and a locale should only borrow this shape if its possessive is gendered too (German since has, for a sharper reason — below). Watch for the same trap in any *new* string that puts an article or an adjective next to an interpolated species name; the standalone growth-stage names (*Maduro*, *Subadulto*) stay default-masculine, which is the normal Portuguese convention for a label that modifies nothing on screen.
  - **German takes the Portuguese shape further: three genders, not two, and an adjective that declines too.** *Dein/deine* splits across masculine, feminine **and** neuter, and the roster hits all three — masculine for most of it (*Goldfisch*, *Oktopus*, *Riesenkalmar*), feminine for *Ohrenqualle* and *Schneeflocken-Muräne*, neuter for *Seepferdchen*. Masculine and neuter share *dein*, so an invariant "Dein %@" is wrong for exactly the feminine species — a quieter failure than Portuguese's, since it looked correct for twelve of the original fourteen. Same fix: `Tank.Completion.Subtitle` is **"%@ ist jetzt ausgewachsen."** and each `de` `Tank.Species.<id>` carries its own determiner (*"Deine Ohrenqualle"*, *"Dein Seepferdchen"*). Two constraints come with that shape. **The placeholder has to stay sentence-initial**: the determiner is baked into the interpolated value with a capital *D*, so moving `%@` into the middle of the sentence would put a capital "Dein" mid-line in all fourteen species. And **a species name carrying an attributive adjective needs two forms**, because the adjective declines after the determiner and drops to lowercase in a running sentence. The original fourteen dodged this (the blue tang is the compound *Paletten-Doktorfisch*), but **Amazon's red-bellied piranha is the first species that does not**, and it is authored the way the rule requires: the Encyclopedia name is the standalone **"Roter Piranha"** while `Tank.Species.piranha` is the weak-declined **"Dein roter Piranha"**. Do not normalise the two to one string — the capital is correct in exactly one of them.
  - **German is written in informal `du`, and covers its whole language on one catalog.** Apple's own German products moved from *Sie* to *du* in 2021, so informal is the platform register, not a tonal liberty — and it suits a cozy habit app besides. Region sub-tags fall back within the language, so `de-AT` (Austria) and `de-CH` (Switzerland) both resolve to `de`; no per-region work, and no script-level split like the two Chinese catalogs need. Terminology follows Apple's German where it differs from the dictionary answer: Mitteilungen (not *Benachrichtigungen*) for notifications, Einstellungen for Settings, Home-Bildschirm for the Home Screen. Two domain choices worth keeping consistent: a tank is a **Becken** (the actual German aquarium-hobby word, and conveniently invariant in the plural, so `%lld Becken` needs no singular/plural split), and a creature is a **Tier** — *Kreatur* carries a monstrous connotation in German that the warm framing can't afford.
  - **Two German conventions the English source will keep pulling you away from.** **Punctuation:** the Gedankenstrich is the spaced Halbgeviertstrich (– ), *never* the em dash (—), which is an Anglo-American convention; the en dash is also the range dash (*8–10 Jahre*), so a catalog that is correct will contain no `—` at all. Copying an English string's dashes across is the default failure, and it is worth grepping for. **Imperatives:** Apple's German uses the full `-e` form on weak verbs (*Wähle*, *Suche*, *Trinke*, *Versuche*), not the clipped spoken form (*Wähl*, *Such*), while strong verbs keep their short imperative (*Gib*, *Nimm*, *Geh*, *Lass*). Mixing the two inside one app is what reads as unedited — and mixing them inside one *sentence* is what reads as machine-translated.
  - **Italian goes one step past Portuguese and German: the possessive is gendered *and* the predicate agrees.** The determiner splits two ways, *il tuo* / *la tua*, and the roster is eleven masculine against three feminine (*rana pescatrice*, *medusa*, *murena*), so it takes the same shape those two established: each `it` `Tank.Species.<id>` carries its own determiner. What is new is the other half of the sentence. Portuguese could close on a noun phrase and German on a predicative adjective that does not decline, but an Italian predicative adjective agrees with its subject, so *"è cresciuto"* is wrong for a third of the roster and there is no invariant adjective to reach for. The fix is to end on a verb plus a fixed noun phrase instead: `Tank.Completion.Subtitle` is **"%@ ha raggiunto la piena maturità."**, where *piena* agrees with *maturità* and never with the creature. **The same trap sits on two strings that have nothing to do with the species table**, because there the placeholder is the user's own creature *name* and its gender is unknowable: `Share.Caption.Completion` is **"%@ ha finito di crescere"** (the *avere* auxiliary takes no agreement) rather than *"è cresciuto/a"*, and `Share.Portrait.FullyGrown` is the noun phrase **"Piena maturità"**. The rule to carry forward is simply that no Italian string may close on an adjective that describes the creature. One smaller thing worth not "fixing": Italian needs the article *before* the possessive, so it is *"Il tuo polpo"* and never a bare *"Tuo polpo"*, and because the article agrees with *tuo* / *tua* rather than with the noun, no elision case arises.
  - **Italian is written in informal `tu`, and covers its whole language on one catalog.** Apple's Italian is informal throughout, so this is the platform register rather than a tonal choice. Region sub-tags fall back within the language, so `it-CH` (Switzerland) resolves to `it`; no per-region work and no script split. Terminology follows Apple's Italian where it differs from the dictionary answer: **Impostazioni** for Settings, **Notifiche** for notifications, **schermata Home** for the Home Screen, **Salute** for the Health app, and *widget* stays the English word and stays invariant in the plural. Two domain choices worth keeping consistent: a tank is an **acquario**, and a creature is a **creatura**. Note the last one is feminine, so anything agreeing with it agrees feminine. **Two nouns do not survive being clipped, and both were caught in review.** A reef is a **barriera corallina**: bare *barriera* is a barrier or a roadblock, so it only reads as a reef where the surrounding sentence has already put you underwater. Encyclopedia prose deep inside a species entry can say *la barriera*; a theme name, an empty-state headline or a scene card cannot, because nothing around them establishes it. And **bere** needs its object: an absolute *continua a bere* is how Italian talks about drinking alcohol, which was the one reading a water-reminder notification could not afford, so while water reminders existed the reminder and its empty state both said *bere acqua*. The same trap waits for any future copy about drinking. Also note *completo* means full rather than finished, and *acquario completo* is a shop phrase for a tank sold with its kit, so a finished tank is **completato**.
  - **French had the same bug as Portuguese and German, silently, from launch — the Satoyama roster is what surfaced it.** `Tank.Completion.Subtitle` read *"Votre %@ est arrivé à pleine maturité."*, and the `être` auxiliary makes the past participle **agree with the subject** — so it was already wrong for every feminine species shipped (*méduse lune*, *baudroie*), and the new roster would have added four more (*tortue*, *bouvière*, *luciole*, *salamandre*). French is not listed above as a gendered-possessive language because its **possessive** genuinely is invariant (*votre*); the agreement hides one clause further along, in the verb. The fix is Italian's, not Portuguese's: **switch the auxiliary so no agreement is possible** rather than move a determiner onto fourteen-plus species names. It is now **"Votre %@ a atteint sa pleine maturité."** — `avoir` takes no subject agreement, and *sa pleine maturité* agrees with *maturité*, which is feminine whatever the creature is. One string changed; every existing species was fixed along with the new ones. **The general rule this teaches: check the whole sentence for agreement, not just the determiner.** Spanish was audited at the same time and is already safe (*"ha alcanzado la madurez plena"* — `haber`, no agreement), as are German (predicative adjectives don't inflect) and the CJK locales.
  - **The two Chinese scripts are separate localizations, not variants.** iOS does **not** fall back between them: a `zh-Hant-TW` device offered only `zh-Hans` resolves to the development region (English), and vice versa. So Simplified serves mainland China, Singapore and Malaysia, while Traditional serves Taiwan, Hong Kong and Macau, and each needs its own catalog entry. Region sub-tags *do* fall back within a script (`zh-Hans-SG` → `zh-Hans`, `zh-Hant-HK` → `zh-Hant`), so no per-region work is required.
  - **`zh-Hant` is derived from `zh-Hans`, not translated independently** — but it is not a character-level transform, because Taiwan differs in vocabulary as well as script (設定 / 資料 / 夥伴 / 網路 / 軟體). The derivation is OpenCC's `s2twp` profile (Simplified → Traditional *with Taiwan phrase conversion*) plus a correction map for what `s2twp` gets wrong: it mis-segments 权限 into "許可權", and it renders several terms in mainland rather than Apple-Taiwan form — Widget is 小工具 (not 小元件), Home Screen 主畫面, tap 點一下, restore 回復, auto-renew 續訂, feedback 意見回饋, advanced 進階, via 透過, plus 帳戶 / 螢光 / 頂端, and *access* is 存取 (在 Taiwan 訪問 means to visit). **It breaks proper nouns that contain 里, in both directions** - it converted the theme name 里山 (Satoyama) into 裡山 by reading 里 in its "inside" sense, while in the same catalog it left a genuine "inside" 里 (魚缸里) unconverted; both need correcting by hand. **It also gets the 只/隻 split wrong in both directions** — Simplified 只 is both the adverb ("only") and the measure word, Traditional splits them, and `s2twp` guesses: it over-converted the adverb in 只有 to 隻有, and separately left a measure word ("3 只夥伴") unconverted where Traditional needs 隻. Both forms must be checked by hand after every run. Two more classes seen in practice: the mis-segmentation 聚集成 → 聚整合; it also swaps Apple-Taiwan's 打開 for 開啟 and 偵測 for 識別, and returns the inanimate 它 where an animal takes 牠; and **units, which `s2twp` does not touch at all** — it converts characters and vocabulary, so mainland 厘米 / 米 survive as 釐米 / 米 where Taiwan writes **公分 / 公尺** (likewise 減震器 → 避震器, and 連線 is a *network* connection, so 連接 is the word for linking to the Health app). Re-deriving after a `zh-Hans` change means re-running that pipeline **and re-applying these corrections**, not hand-editing both catalogs.
  - **Traditional Chinese is deliberately absent from the snapshot axis.** `SnapshotLanguage` carries `en`, `de`, `es`, `fr`, `it`, `pt`, `ja` and `zh-Hans` only. Layout risk is what a language baseline tests, and `zh-Hant` has the same per-glyph metrics and near-identical string lengths as `zh-Hans` — which *is* covered — so another axis would add ~215 baselines that can only ever restate what the Simplified set already proves.
  - **Spanish is on the axis even though French already covers Romance-language expansion**, because the aggregate is the wrong measure. Across the catalogs Spanish is *shorter* than French on balance (median 0.97× its length), so on totals it is redundant. It diverges precisely where a baseline earns its keep — **short labels in canvases that cannot grow**: "Suscripción activa" is 3.0× the French Settings status label, "Sonido desactivado" 2.0× a quick-stat pill caption, "De por vida" 2.2× the lifetime plan title, "Caballito de mar" 1.6× a species name that must fit a watch complication. A median ratio near 1.0 hides those; only the per-string tail predicts overflow, so judge a candidate language on its longest fixed-canvas strings, never on its average. Note the worst offender is a *correctness* fix, not sloppiness: the French "Abonné" and a Spanish "Suscrito" are both gender-locked masculine, and the gender-neutral "Suscripción activa" is simply longer — accuracy and fit pull against each other here, and accuracy wins.
  - **Portuguese is on the axis for the same reason, and it is the case that proves the rule generalizes.** Its median is 1.14× English — *below* French's 1.19× and level with Spanish — so a third Romance language looks like pure duplication on the aggregate. The tail says otherwise, and it lands on the canvases that cannot grow: the watch-complication description is 1.3× the longest of the other two ("O progresso de água e passos do seu aquário."), the share-card banner 2.1× ("Totalmente crescido" against a six-letter French "Adulte"), and the species names that have to fit a complication run past every other rendering ("Água-viva-da-lua", "acará-bandeira"). "Compartilhar" is likewise the longest Share label in the catalogs. Three Romance languages on the axis is not redundancy — each one's tail overflows somewhere the other two don't.
  - **German is on the axis, and it is the sharpest illustration of the rule.** Its median is **1.12× English — *below* French's 1.19×** and level with Spanish and Portuguese, so by the aggregate it is the most redundant-looking candidate yet; by the tail it is the most dangerous one on the list, because German builds a single long compound where the Romance languages use short words with spaces to break at. The tail lands on the two tightest canvases in the app: **"Ausgewachsen" is 2.0× every other locale's terminal growth stage** (*Mature* / *Maduro*), and that string renders both in a watch complication and in the day-counter line that shares its row with four quick-stat pills; **"Einstellungen" is 1.62×** on the tab-bar label, and unlike Spanish — which can reach for Apple's short *Ajustes* — German has no shorter option, because *Einstellungen* already **is** Apple's own. **"Kampffisch" is 2.0×** a species name every other locale leaves as the untranslated *Betta*, making German the only language in which that gallery caption has any length at all. Check those three first when the German baselines are recorded.
  - **Italian is on the axis, and it is the case where the tail moved to a canvas none of the others pressure.** A fourth Romance language looks like the most redundant candidate yet, and the aggregate says exactly that: its median is **1.18× English, a hair under French's 1.19×** and level with Spanish, Portuguese and German. The tail lands on the **tab bar**, where Italian is the widest in the catalog at **28 characters across the three labels** (*Acquario* · *Galleria* · *Impostazioni*) against German's 26 and French's 23. That is a different failure mode from German's and worth stating separately: German pressures the bar with **one** long compound, Italian with **three medium labels at once**, which is what a three-slot bar dividing its width actually breaks on, and no single-label measurement predicts it. Italian also has no escape hatch, for the same reason German has none: where Spanish can pick Apple's short *Ajustes*, Apple's Italian for Settings **is** *Impostazioni*. Behind that it carries the longest day-counter line (27 against a 24-25 field) and ties French for the longest gallery caption (*"Murena fiocco di neve · 10 giorni"*). Check the tab bar first when the Italian baselines are recorded, then the day-counter row.
  - **One Italian string was shortened on the strength of that measurement, and it should stay short.** `GrowthStage.Hatchling` was first written *"Avannotto vitellino"*, the precise aquaculture compound and a match for the Spanish *"Alevín vitelino"* and French *"Alevin vésiculé"*. At 19 characters it made the day-counter line 30, against a 24-25 field, and that line shares its row with four quick-stat pills. It is also **stage 1 of most fish**, so it is not a tail case at all: it is the first thing an Italian user reads on day one of their first tank. It is now **"Appena schiuso"**, which follows Portuguese's *"Recém-eclodido"* in going plain rather than technical, matches the register of the English *"Hatchling"* (itself the plain word, not the technical one), and brings the line back to 25. The compound was also coined rather than established, which is what tipped it. Do not restore it without re-measuring that row.
  - **The Satoyama and Amazon rosters then turned that length fix into a correctness rule, and it now binds every locale.** `GrowthStage.Hatchling` is shared by the freshwater crab, the Japanese pond turtle and the giant salamander, so a *fish* word is simply wrong there — which is what Spanish's *"Alevín vitelino"*, French's *"Alevin vésiculé"* and Chinese's *初孵仔鱼* were. All three now use the plain form Italian and Portuguese already had (**"Recién eclosionado"**, **"Nouvellement éclos"**, **初孵幼体**). The same audit moved Japanese's `Juvenile` and `SubAdult` off 幼**魚** / 若**魚** — "young fish", rendered on nine non-fish including a turtle, a dolphin and an octopus — onto the taxon-neutral 幼体 / 亜成体 that Chinese already used; and `Larva` off Chinese's 浮游幼体 ("planktonic"), which is right for the blue tang and wrong for the electric eel's nest larva and the genji firefly's streambed larva, onto 幼生. **The rule to carry forward: a stage key shared across taxa must be worded for the whole set, so check `GrowthStage` usage before reaching for the precise word in any one animal's vocabulary.**
  - **When a language has no word for the whole set, split the key rather than settle for the least-wrong word.** `Larva` hit exactly that in the 3.0.0 Japanese review: Japanese and Chinese call a fish larva 幼生 but an insect's 幼虫, the word the firefly's own next stage is built on (終齢幼虫, 末龄幼虫), so the ladder read 幼生 then 終齢幼虫. The firefly now points at `GrowthStage.InsectLarva` while the four larval fish keep `GrowthStage.Larva`, the same move as the shark's pup (Features §3.7.1). The stage id stays `larva`, since it is the sprite suffix. `GrowthStageNameTests` checks every stage key the catalog uses resolves in all nine languages, because a missing one draws itself on the day line.
- **Future locale additions** are **AI-translated directly into the String Catalogs**. No `.xliff` export/import round trip, no hired translators, no third-party translation SDK — the catalogs are edited in place and reviewed in place. Adding one is four steps, and the first two silently do nothing if skipped: **(1)** register the code in the Xcode project's `knownRegions`, or the app never advertises the language; **(2)** translate every catalog — the per-feature `Localizable.xcstrings` *and* the three `InfoPlist.xcstrings`, since a missing permission string falls back to English inside a system sheet; **(3)** add the case to `AppTesting`'s `SnapshotLanguage` and re-record, budgeting ~half the English baseline count (Conventions §13.2) — *skip this only when the new locale shares both script metrics and string lengths with one already on the axis, as `zh-Hant` does with `zh-Hans`*; **(4)** run a **separate AI review pass** over the finished catalogs — a fresh pass reading only the translation against its key and comment, not a re-read by whatever produced it. Steps 1–3 are mechanically verifiable; step 4 is the only thing that judges whether the copy reads naturally, so it stays a distinct pass rather than being folded into the translation.

  **The review pass is worth its cost, and what it catches is mostly systemic rather than one-off.** Run over two new morph descriptions across eight languages, it returned findings in all eight, and three of them were the *same* defect repeated in most or all of them - each traceable to one English phrase rather than to eight independent slips:
  - **A spatial preposition used figuratively comes back literal.** "A tuxedo turns up **under** nearly every tail" means *in combination with*; it arrived as physical position in all seven non-English catalogs (下に, bajo, embaixo de, unter, 下面, sous, sotto) - and in Japanese that made the copy factually wrong, since the marking sits on the body in front of the tail. Every language's *shipped* `Fact3` had already used the right preposition, so the fix was uniform and the English was moved to "with" to match its own fact.
  - **A metaphor names a thing in the target language.** "The American show **bench**" is a figure for the judging; it calqued into furniture, where "a class does not exist on a table" is a category slip a reader cannot recover. The pass caught four (卓上, 评审台, table de concours, tavolo di concorso) and moved them to the judging register - but it **missed Spanish**, whose `la mesa` shipped and was only found by a later pass over that catalog alone, and German (`Schautisch`, then a bare `auf dem Tisch`) and Portuguese (`na mesa`) still carry it. That is a more useful lesson than the count: **finding a systemic calque in some catalogs is no evidence it is absent from the others**, so grep the whole set for the figure rather than repairing only the locales one pass happened to name. The fix is always the register the catalog already owns - Spanish had *nombre de concurso* and *sentido de concurso* two entries away.
  - **A synonym invents a second word for something the catalog has already named.** "A block, not a **pattern**" reached for a different noun than each locale's own `Fact1` for the identical claim, one paragraph away on the same screen.

  So: **before writing a new string, read that key's siblings in the target language.** The shipped `Name` / `Blurb` / `Origin` / `Fact*` fix the vocabulary, and a description that invents its own is inconsistent in the one place the reader can see both at once. And **assume any English idiom, metaphor or figurative preposition is a trap** - it is the most likely thing to arrive as a calque, and the least likely thing a fluency check catches, because the calque is usually grammatical.

  The pass also earns its keep on the ordinary cases: a French `voiles` that means the veiltail specifically rather than finnage in general (a wrong claim, not a wrong word), and - in `zh-Hant` - 牠 applied to a *trait*, which is the mirror of the `s2twp` failure noted above. The converter under-applies 牠 to animals; a human writer over-applies it to everything the English called "it".
- **Strict rule (enforced from day one):** zero hardcoded user-facing strings in code. Every string runs through the catalog, no exceptions. SwiftLint custom rule flags any literal `String` passed to `Text(_:)`, `Label(_:)`, alert titles, etc. that's not a `LocalizedStringKey`. Prevents painful retrofitting when locales are added.

### 3.4 Light + dark mode

- Pixfin follows the user's **system Appearance** by default, with an optional in-app **Settings → Appearance** override (System / Light / Dark; default System) applied via `.preferredColorScheme` at the window root. Per Features §3.18.
- **Color sourcing rules (enforced in code review):**
  - SwiftUI semantic colors only: `.primary`, `.secondary`, `.tertiary`, `.accentColor`, `.background`, `Color(.systemBackground)`, etc.
  - Custom colors live as named entries in `Assets.xcassets/*.colorset` with both *Any Appearance* and *Dark* variants set
  - **No hex literals in Swift code.** SwiftLint custom rule flags `Color(red:green:blue:)`, `UIColor(red:...)`, and any `init(hex:)` extension call outside the asset-catalog wrapper layer.
- **Liquid Glass material** adapts automatically — no per-mode tuning needed for the chrome.
- **SpriteKit tank scene:**
  - Sprite atlases (creatures) are shared across modes — line art and base shading are mode-invariant.
  - The scene's **tonal / lighting layer** swaps based on `traitCollection.userInterfaceStyle`: water gradient, light-caustic shader uniforms, and ambient overlay color shift between Light and Dark.
  - **Over-water chrome text picks dark-vs-white from the *scene's* Light-mode brightness**, not just the system Appearance: `sceneOverlayForegroundStyle` / `sceneOverlayNavigationBarStyle` render **dark** text in Light mode over a bright scene (`SceneOverlay.isBrightInLightMode(journeyID:)` - freshwater-drift / quiet-pond / tropical-reef-swim / sunset-reef / dragon-gate / petal-raft / maple-fall / snow-viewing / flooded-forest / river-storm, plus the Gallery Open Water scene and the Encyclopedia Kelp Garden scene, which declare `brightInLightMode: true` directly - but **not** Still Water, which was on that list until its palette became saturated in both appearances and its chrome went back to white) and **white** otherwise; every scene is dark enough for white in Dark mode (Stack §3.1.1).
  - `TankScene.didChangeColorScheme(_:)` is invoked from the SwiftUI wrapper via `onChange(of: colorScheme)` to update uniforms without rebuilding the scene tree.
- **Widget timeline** invalidates and rebuilds entries when system appearance changes — `WidgetCenter.shared.reloadAllTimelines()` triggered from `traitCollectionDidChange`.
- **The theme gradient does *not* follow appearance where white chrome sits on it — `SharedUI.ThemeBackdrop` pins the dark stops.** Four surfaces draw the four `Theme.<Biome>.Stop1…4` colors as a full-opacity backdrop with hardcoded white text over them: the Gallery-entry and Creature-detail hero cards, and the two share cards (`CreaturePortraitCard` / `TankProgressCard`) — though the cards reach it only as a **fallback** now, since they draw the tank's own journey water instead (`ShareWaterBackdrop`, §3.1.2). The home-screen widget was a fifth until it moved onto its journey's own water, which it pins to the dark palette for the same reason (§7). The Light halves of those stops are pale by design, so following the appearance meant white-on-pale: measured against white the Light stops run **1.15:1 (Satoyama Stop1) to 4.86:1 (Deep Sea Stop1)**, and **only Deep Sea cleared the 4.5:1 WCAG floor anywhere** — the other four failed even the 3:1 large-text floor at *every* stop. It was worst on the widget, which draws no text shadow: on **Freshwater its whole tile rendered at 1.31:1** against a §3.11 accessibility baseline that promises high contrast. Pinned to the dark stops the same text measures **4.89:1 to 20.93:1**. `ThemeBackdropContrastTests` holds that floor per stop, so a future palette edit that breaks it fails rather than ships.
  - **Why not the other two fixes.** *Darkening the Light stops* would repaint the gallery grid, the paywall's theme bands and the completion aura to fix a defect none of them have. *Appearance-adaptive text* (the `sceneOverlayForegroundStyle` move, which is right for the journey scenes) **cannot work here at all**: Amazon's Light gradient spans too wide a luminance range for any single text colour — white bottoms out at 1.55:1 on Stop1 and black at 2.99:1 on Stop4, so neither clears the floor across the four stops.
  - **The precedent is already in the tree:** `CreatureRosterCard` pins `.environment(\.colorScheme, .dark)` for exactly this failure over the Open Water stops, and its light and dark snapshot baselines are byte-identical as a result.
  - **Two surfaces deliberately keep the ambient appearance**, because neither draws white on the gradient: `GalleryCell` (stops at 0.5 opacity over clear glass so the Gallery water scene reads through, caption *below* the tile) and the paywall's theme-band tile (swatches, label underneath).
  - **Known residual, not closed here:** the share and hero cards still de-emphasise a few labels with a 0.85 / 0.7 white, which on **Freshwater's Stop4 alone** composites to 4.05:1 / 3.30:1. Every other theme clears both (5.84:1 / 4.55:1 worst). The gap is one colorset — that stop is the lightest in the whole dark catalog at 4.89:1, against 7.33:1 for the next lightest — so darkening `Theme.Freshwater.Stop4`'s dark variant would close it. Left alone rather than changed as a side effect of a contrast fix, since it is a shipped Dark-mode design value. (The widget has no residual: its secondary lines dropped that opacity and are de-emphasised by size alone.)
- **Testing:** `swift-snapshot-testing` captures every reducer's view in both `.light` and `.dark` color schemes. Snapshot diff failures block merge.
- **Pre-launch asset audit:** every `*.colorset` and `*.imageset` in `Assets.xcassets` validated to have both Light and Dark appearance variants. CI script greps for missing entries. **Exception:** creature growth-stage sprites in `CreatureArt/Resources/Assets.xcassets` are mode-invariant by design (line-art + base shading don't change between Light/Dark — see §3.4 sprite bullet); they ship a single *universal* image and are excluded from the Light/Dark requirement. The audit script must skip the per-species sprite folders.

### 3.5 Audio (ambient soundscapes)

Each journey plays a quiet, looping **ambient soundscape** on the Home tank scene (per Features §3.8.2). One merged loop per journey; the app never mixes layers at runtime.

- **`AmbientAudioService`** — a `@Dependency`-registered `actor` in the **`AudioServices`** target (with `SoundEffectService` and the bundled loops) wrapping `AVAudioEngine`. `play(journeyID:sequence:)` / `stop(sequence:)` are its whole surface; the Tank reducer drives them through effects (never inline), and tests swap in `Inert` / `Unimplemented` / `Recording` stubs. `AudioServices` is a leaf consumed only by `Tank` — kept out of `AppDependencies` so the watch / widget / complication (which link `AppDependencies` but never play audio) don't bundle the ~8MB of loops.
- **Every command carries a sequence, and a stale one is DROPPED.** Each `play` / `stop` is stamped with the Tank decision it came from (`TankFeature.State.ambientAudioSequence`, counted up only when the desired loop actually changes), and the service ignores anything older than the newest it has applied. This is load-bearing, not defensive: each command travels in its own unstructured `Effect.run` task handing work to an actor, and **Swift guarantees no ordering between two such tasks** — the one issued second can arrive first. The window is wide because `play` decodes ~900 KB of AAC before it starts a loop. Without the stamp, a tank completing while its journey loop was still starting could leave the **journey** bed under the celebration screen, permanently: the reducer's `audioJourneyID` is an optimistic mirror that already read `tank-complete`, so no later lifecycle tick re-issued anything and only a relaunch cleared it (an already-archived tank issues one command and has nothing to race). Pinned by `celebrationLoopWinsWhicheverOrderTheCommandsLand` in `TankFeatureTests`, which lands both commands last-first against a double that models the engine.
- **Gapless looping.** An `AVAudioPlayerNode` schedules a pre-decoded `AVAudioPCMBuffer` with `.loops` — sample-accurate, so the authored crossfade seam survives. (`AVAudioPlayer.numberOfLoops` can drop a frame at the wrap; the async `scheduleBuffer(...)` overload must be avoided — it suspends until the buffer finishes, which for a loop is never.)
- **Session.** `.ambient` + `.mixWithOthers` — obeys the hardware ring/silent switch and layers over other apps' audio without interrupting it.
- **Assets — by id, in the bundle.** One `<journeyID>.m4a` per journey under `Sources/AudioServices/Resources/Audio/`, resolved by id (`Bundle.module.url(forResource: journeyID, …)`) just like the sprite convention (§5.3.1). A journey with no file resolves to silence (no crash). Loops are AAC 256k, ~0.9 MB each; the shipped asset is the **merged** loop (raw layer files / WAV masters are working files, never bundled).
- **Loudness standard.** Every loop is normalized to **≈−29 LUFS** (K-weighted, ITU-R BS.1770) with a **−1 dBFS true-peak ceiling** — *not* peak-normalized — so journeys match *perceived* loudness, not just peak. `freshwater-drift` is the reference level.
- **Off by default + gated.** A `@Shared(.appStorage("soundEnabled"))` flag (off by default; local appStorage, persists in both configs per §8.1) gates playback alongside scene-visibility + foreground. Flipped from the in-scene speaker button and a Settings row (both write the one key). The live service plays at a fixed `ambientVolume` (−6 dB) for a comfortable in-app *absolute* level — separate from the cross-journey loudness match.
- **Thunder is a one-shot, not a layer in the `river-storm` loop** - `thunder-crack` / `thunder-clap` / `thunder-roll`, played through `SoundEffectService` at the exact strike times the lightning is drawn from (§3.1.1 has the scheduling and the gates; `SharedUI.ThunderCue` picks which cue per strike). Three of them because the flash fires on an ~8 s mean interval for as long as the tank is open, and one identical clap every eight seconds would be the least ignorable thing in the app.
- **Those three are mastered to phone-band audibility, NOT to integrated LUFS - and the difference is the whole reason this changed.** The thunder that shipped inside the loop was a pure sub-bass event: **+31 dB in 20–80 Hz and +27 dB in 80–250 Hz over the rain, and exactly 0 dB above it anywhere over 800 Hz.** iPhone speakers roll off steeply below ~500 Hz, so measured through a phone-speaker response against the rain bed it sat **19 dB *below* the rain** - not quiet, absent, on the device most people use. An earlier audition had already boosted it +8 dB, which is why "make it louder" is the wrong lever: boosting inaudible sub-bass only spends headroom. The three cues are instead normalized so their **loudest 400 ms, filtered to 500 Hz–5 kHz, clears the rain bed by +13 / +10 / +8 dB**, subject to the same −1 dBTP ceiling. That leaves their integrated readings at −20.6 / −15.5 / −12.3 LUFS, i.e. the roll looks far hotter than the house ≈−20 LUFS one-shot convention. **It is not - that is K-weighting counting sub-bass the speaker will never reproduce. Do not "correct" these back toward −20 LUFS; that is exactly the edit that made the storm silent.** (`thunder-roll` also carries a static +10 dB bell at 800 Hz for the same reason: it moves energy into the band the phone can play instead of inflating the sub, which keeps it from becoming a boomy blast on headphones.)
- **`river-storm.m4a` is therefore rain only, and the rain got *louder* for free.** Because the loops are normalized on **integrated** loudness, carrying one big low-frequency event forced the bed down 2.91 dB to keep the file at −29.3 LUFS. With the thunder out, the rain-only bed ships at its own −29.3 (measuring −29.4 encoded), 100% dense with a 0.48 dB seam - so it now matches every other journey exactly and is 2.9 dB louder than it was. Its LRA drops from 9.6 LU to 0.9 LU, which is what a steady bed with no events should read. **The generalisable rule: an integrated-loudness target makes every loud event in a loop a tax on that loop's bed, so an event that wants to be loud belongs in a one-shot.**
- **iOS-only surface.** Only the iOS app plays audio (the widget + watch never call the service); `AVAudioSession` config is `#if os(iOS)`-guarded.

---

## 4. Module structure

**Per-feature SPM targets, one `Package.swift` at repo root.** The Pixfin codebase is a single Swift package with many internal targets — one per feature, plus shared `Models`, `SharedUI`, and `AppDependencies` targets. The iOS app, widget extension, and watch app are thin Xcode targets that depend on the package products they actually need.

This shape is chosen specifically because Pixfin ships **three Apple targets in v1** (iOS app, Widget, Watch — per Features §3.1, §3.4). With three targets, the per-file Target Membership matrix becomes a maintenance burden almost immediately. SPM products replace that matrix with a declared dependency graph the compiler enforces.

### 4.1 Repository layout

```
Pixfin/
├── Package.swift                    // single package, ~15 internal targets
├── Packages/
│   └── CreatureArt/                 // its OWN package: the 32 species sprite folders (~115MB) and one Bundle accessor.
│                                    // Separate so nothing can reach it but through its product; NOT linked on watchOS
├── Sources/
│   ├── Models/                      // Tank, Companion (marine creature), Journey + Keyframe + ParticleConfig, Entitlements, @Shared keys — zero internal deps
│   ├── SharedUI/                    // DesignTokens, reusable components, colorsets + String Catalogs — depends on Models
│   ├── AppDependencies/             // HealthKitClient, StoreKitClient, SpeciesRepository, JourneyRepository, etc. — depends on Models
│   ├── AudioServices/               // AmbientAudioService + SoundEffectService + bundled loops — leaf, consumed only by Tank (keeps audio off watch/widget)
│   ├── AppTesting/                  // shared test helpers (Theme, DeviceConfig, Inert*/Unimplemented* stubs, SnapshotAlertOverlay) — only test targets depend on it
│   │
│   ├── Paywall/                     // leaf - depends on Models, SharedUI, AppDependencies, TankBackground (reef-swim paywall backdrop), Progression (the walk page's plan), CreatureCarousel (the new-tank gate's carousel, the companion's tank, and the prices page's wall of creatures), CreatureSimulation (the swimming companion, on the walk page's card)
│   ├── CreatureCarousel/            // the carousel of every creature, the wall of them the paywall's prices page draws (CreatureWall), and ChosenCreatureLabel; drawn by onboarding's companion page and the paywall; → Models, SharedUI, AppDependencies, TankBackground
│   ├── Encyclopedia/                // leaf
│   ├── CreatureSimulation/          // leaf (SpriteKit bridge state); also CreatureShowcaseView, the tank's creatures without a tank
│   ├── Progression/                 // leaf (metric → growth rules)
│   ├── WalkReminders/               // leaf - the walk-reminders schedule (the water-reminders schedule until 3.0.0)
│   ├── HealthSync/                  // leaf (background coordinator, no UI surface)
│   ├── Progress/                    // the Progress tab; reads HealthKit via AppDependencies (SwiftUI Charts via the shared SharedUI.BarChartView); → Progression
│   ├── Onboarding/                  // → CreatureSimulation (the creatures that swim and react), CreatureCarousel (the companion page), Widgets and GlanceShowcase (the placement page's widget tile and watch), Progression (the plan), WalkReminders (the reminders page)
│   ├── Feedback/                    // leaf — bug/idea form → support email via MailComposeService (Features §3.20)
│   ├── WhatsNew/                    // leaf - the changelog catalog + its pushed screen; no reducer (Features §3.22)
│   │
│   ├── ThemePicker/                 // → Paywall   (also hosts `SpeciesPickerFeature` + `CreatureNamingFeature` for the new-tank flow's later steps)
│   ├── CreatureDetail/              // → Encyclopedia
│   │
│   ├── Tank/                        // → CreatureSimulation, Progression, CreatureDetail, WalkReminders, ThemePicker
│   ├── Gallery/                     // → Encyclopedia   (species collection grid, per-species roster, archived-creature entry)
│   ├── Settings/                    // → Paywall, ThemePicker, Feedback
│   │
│   ├── AppRoot/                     // → Tank, Progress, Gallery, Settings, HealthSync   (planned name; avoids clash with the App/ Xcode target folder)
│   ├── Root/                        // → AppRoot, Onboarding, GlanceShowcase
│   ├── GlanceShowcase/              // the DEBUG App Store screens RootView can swap the app for: 06_Glance's widget and watch on black, the water behind each screenshot, the watch deck's page; and WatchGlanceMockup, the watch it draws, which onboarding draws too; → Models, SharedUI, AppDependencies, TankBackground, Widgets, WatchUI
│   ├── Widgets/                     // iOS home-screen widget (TankWidget + provider + views) — mounted by Widget/; → Models, SharedUI, AppDependencies, Progression
│   ├── WidgetGuideUI/               // the widget how-to sheet Settings and the tank present, its steps' pictures of iOS drawn in code; → Models, SharedUI, Widgets
│   ├── WatchUI/                     // watchOS app feature layer — mounted by Watch/
│   └── WatchComplications/          // watchOS complication (WidgetKit) — mounted by WatchWidget/
│
├── Tests/
│   ├── ModelsTests/
│   ├── SharedUITests/
│   ├── AppDependenciesTests/
│   ├── OnboardingTests/
│   ├── RootTests/
│   │   └── __Snapshots__/
│   └── ... (one test target per Sources/ target that has logic worth testing)
│
├── App/                             // iOS app Xcode target
│   ├── EntryPoint.swift             // @main App + UIApplicationDelegateAdaptor — mounts RootView
│   ├── Resources/
│   │   └── Assets.xcassets          // app icon, launch screen, global tokens
│   ├── Localization/
│   │   ├── Localizable.xcstrings    // shared user-facing strings
│   │   └── InfoPlist.xcstrings      // permission prompts, app name
│   ├── Scene/
│   │   └── TankScene.swift          // SpriteKit — depends on TankFeature state
│   ├── Info.plist                   // partial — CFBundleURLTypes registers the pixfin:// scheme (merged with INFOPLIST_KEY_* via GENERATE_INFOPLIST_FILE)
│   └── xcconfig
│
├── Widget/                          // widget extension Xcode target
│   ├── PixfinWidgetBundle.swift     // @main WidgetBundle — mounts TankWidget from the Widgets product
│   ├── Configs/                     // Debug/Release xcconfig + PixfinWidget.entitlements (App Group)
│   ├── Localization/InfoPlist.xcstrings
│   └── Info.plist
│
├── Watch/                           // watchOS app Xcode target
│   ├── PixfinWatchApp.swift         // @main App — mounts WatchAppView from the WatchUI product
│   ├── Configs/                     // Debug/Release xcconfig + PixfinWatch.entitlements (own App Group)
│   └── Localization/InfoPlist.xcstrings
│
└── WatchWidget/                     // watch complication extension Xcode target
    ├── PixfinWatchWidgetBundle.swift  // @main WidgetBundle — mounts the Widget from WatchComplications
    ├── Configs/                     // xcconfig + PixfinWatchWidget.entitlements
    └── Info.plist
```

**`EntryPoint.swift` is the only file in each Apple-target folder that owns the `@main` attribute.** It is intentionally thin: declare the SwiftUI `App` (or `WidgetBundle`), wire any `UIApplicationDelegateAdaptor` (e.g., Sentry / PostHog init), and instantiate the root store from the package. All app logic lives behind that boundary in package targets — the `Root` package product for the iOS app, `Widgets` for the widget, etc. (Reducer types inside those packages keep the `*Feature` suffix — `RootFeature`, `TankFeature` — but the package targets / folders that contain them drop the suffix.) This matches the PhotoCRM pattern: `EntryPoint.swift` holds the `@main`, `RootFeature.swift` (inside the `Root` package target) holds the actual reducer + view.

**Per-feature String Catalogs** live next to their feature target as `Sources/<Feature>/Resources/Localizable.xcstrings` (e.g. `Sources/Encyclopedia/Resources/Localizable.xcstrings`, `Sources/Settings/Resources/Localizable.xcstrings` — per §3.3). Each feature's catalog is namespaced by its target's `Bundle.module` so the identical filename across targets does not collide. Global strings (chrome, nav, errors) stay in `App/Localization/Localizable.xcstrings` under the iOS Xcode target folder (not the `App` package target).

### 4.2 Xcode target → package product wiring

Each Apple-required target depends only on the package products it actually uses:

| Target | Package products it depends on |
|---|---|
| iOS app (`App/`) | `Root` (transitively pulls everything) — and `Root` alone declares `CreatureArt`, making the app the one shipping product that carries the ~93MB catalog |
| Widget extension (`Widget/`) | `Widgets` (→ `Models`, `SharedUI`, `AppDependencies`, `Progression`) — renders a cached `WatchTankSnapshot` from the App Group (§7), not the live SpriteKit scene. Links **no** `CreatureArt`: it reads its one creature sprite from `CreatureSpriteCache`, which is what keeps a second ~93MB copy out of the app |
| Watch app (`Watch/`) | `WatchUI` (→ `Models`, `SharedUI`, `AppDependencies`, `Analytics`, `Progression`) |
| Watch complication (`WatchWidget/`) | `WatchComplications` (→ `Models`, `SharedUI`, `AppDependencies`, `Progression`) - its three families are SharedUI's `TankAccessory` views, the Lock Screen's too |

Per-file Target Membership reduces to **zero**. If a file needs to be in a target, it lives in a package product that target imports.

### 4.3 Why per-feature SPM targets (over single-target)

- **Cross-target sharing without the matrix.** Widget + Watch each declare their package-product dependencies once. No per-file Target Membership checkboxes.
- **Compile-time layering enforcement.** A feature target *cannot* import a sibling that isn't in its `dependencies:` list — the compiler blocks it. The "no cross-feature imports" rule from §4.4 stops being convention and becomes a build error.
- **Testable in isolation.** Each feature target gets its own test target — no test-helper bleed between unrelated features.
- **Better incremental builds at scale.** Touching `Encyclopedia` recompiles `Encyclopedia` + `CreatureDetail` + `Gallery` + `Root`, not the whole app.
- **Forces clean delegation.** TCA's `delegate(.X)` actions become the contract between targets; child features stay leaves and never import parents.

The trade is up-front Package.swift plumbing and a small Xcode/SPM overhead at ~15 targets. Acceptable price for solving the three-target sharing problem at v1.

### 4.4 Dependency rules (compiler-enforced)

The dependency graph is a strict DAG. Direction rules:

- **Models** has zero internal deps — it is the bottom of the graph.
- **CreatureArt** is not in this graph at all — it is a **separate local package** (`Packages/CreatureArt/`) holding the ~115MB sprite catalog and one `Bundle` accessor, with zero dependencies of its own. **Only `Root` and `AppTesting` link it** (plus `AppDependenciesTests`, which links no `AppTesting`), and that list is load-bearing rather than incidental: a resource bundle is copied into every product that links its target, so each new dependency edge is another ~93MB copy shipped. **Never add `CreatureArt` to `SharedUI`, `Widgets`, `WatchUI` or `WatchComplications`** — the first puts it in every product at once, and the other three are precisely the products that must not carry it. Call `Species.image(_:)` in `SharedUI` from anywhere; it resolves the bundle at runtime and needs no link.
- **SharedUI** and **AppDependencies** depend only on `Models` (plus, for `SharedUI` on iOS, `CreatureArt` per above).
- **Leaf features** (Paywall, Encyclopedia, CreatureSimulation, Progression, WalkReminders, HealthSync, Onboarding, Feedback, WhatsNew) depend on `Models`, `SharedUI`, `AppDependencies` - and nothing else feature-shaped. `WhatsNew` is the thinnest of them: `SharedUI` only, and no reducer at all. `Onboarding` is the exception that makes it mid-tier in practice: it links `CreatureSimulation`, whose `CreatureShowcaseView` swims the reader's companion on the meet and rating pages, and page one's betta in its drawn tank, on the tank's own motion and reactions, `Widgets`, which is not a feature, for the placement page's real widget tile, `GlanceShowcase` for the watch under it, `Progression`, a leaf, so the meet page's bar and page one's drawn tank count to a first tank's real budget and the plan page projects the reader's week onto the next tank's, through the `StepPace` the paywall's walk page reads too (Features §3.10), and `WalkReminders`, a leaf that presents nothing, so the reminders page queues its reminder through `WalkRemindersFeature.schedule`. Nothing it links depends back on it. `Paywall` takes two of Onboarding's edges. It links `Progression`, a pure rules leaf, so the plan on its walk page promises what the next tank will actually ask for (`ProgressionBudgets.stepsBudget(forTankOrdinal:)`, `WalkPlanProjection`); `Progression` presents nothing and depends on nothing feature-shaped. And it links `CreatureSimulation`, whose `CreatureShowcaseView` swims the chosen companion on the walk page's card, which makes it mid-tier in practice too: that brings `CreatureDetail` and `Encyclopedia` along, as it does for the tour, so neither of those two may ever present the paywall again, as the Encyclopedia's locked sections did under freemium, because it would be a cycle. Nothing the paywall links depends back on it, so it can still be presented from anywhere else. Both also link `CreatureCarousel`, the carousel of every creature lifted out of `Paywall` so the tour's companion page can draw it without linking the paywall, and home to the prices page's wall of creatures beside it: it depends on `Models`, `SharedUI`, `AppDependencies` and `TankBackground`, and presents nothing.
- **Mid-tier features** (ThemePicker, CreatureDetail, Gallery, Settings, Progress) may depend on leaf features they present. They never depend on each other. Progress presents nothing; its one feature edge is `Progression`, a rules leaf, for the plan's arithmetic.
- **Tank** is the thick aggregator — depends on every sub-feature it composes (CreatureSimulation, Progression, CreatureDetail, WalkReminders, ThemePicker). It also re-queues the walk reminders itself when the day's goal moves (Features §3.15), through `WalkRemindersFeature.schedule`, the one function that queues a reminder, so the sheet, the tank and launch cannot queue different text for the same schedule.
- **AppRoot** depends on the four tab features (Tank, Progress, Gallery, Settings) + HealthSync.
- **Root** depends on `AppRoot` + `Onboarding`, plus the `GlanceShowcase` leaf (the DEBUG App Store screens it can swap the whole app for).
- **GlanceShowcase** is the one leaf that depends on `Widgets` **and** `WatchUI`, and the only place in the app that draws the watch glance, which otherwise belongs to another device. Its `WatchGlanceMockup` is the one watch both 06_Glance's second screen and onboarding's placement page draw, so `Onboarding` depends on it as well as `Root`. Both ship only in the app, so the bezel artwork it carries cannot reach the widget or the watch. (The widget has one other in-app mount too: that same onboarding page.)

(Bare names above refer to package targets / folders; the reducer types inside them keep the `*Feature` suffix per §12.1 — e.g. `Sources/Tank/` contains `TankFeature.swift`.)

Convention layered on top of the compiler:

- **Children expose `delegate` actions only; parents react.** The leaf rule `Paywall` → presentable from any feature only works because `Paywall` imports no feature target that could ever present it - its one feature-shaped edge is `Progression`, a rules leaf that presents nothing. Same for `Encyclopedia`.
- **Entry-point context flows down via `State.init(entryPoint:)`; results flow up via `delegate(...)`.** The paywall doesn't need to know who triggered it — just that an enum case identifies the trigger for analytics and post-purchase routing the parent owns.
- **`AppDependencies/` clients never import a feature.** Stateless leaves.

If a planned dependency would create a cycle, lift the shared concern into `Models/` (via `@Shared` state) or into a new leaf feature. This rule is what prevents the navigation graph from collapsing back into a tangle.

---

## 5. Persistence

All persistent state goes through Point-Free's [`swift-sharing`](https://github.com/pointfreeco/swift-sharing) library — the same `@Shared` system used for cross-target state in §2.3. **No SwiftData. No Core Data. No separate ORM.** The persistence strategy is whatever swift-sharing exposes.

| Data | Strategy |
|---|---|
| User settings, IAP entitlements | `@Shared(.appStorage(...))` — UserDefaults (App Group suite) |
| Tank state, gallery | `@Shared(.fileStorage(...))` - file-based in App Group container |
| Cached HealthKit aggregates | `@Shared(.inMemory(...))` for live values, `.fileStorage` for last-known-good snapshot |

### 5.1 Why swift-sharing instead of SwiftData / Core Data
- **TCA-native** — no two-source-of-truth problem between a database and reducer state
- **App Group sharing is trivial** — the same `@Shared` key works across the iOS app and its widget (same-device App Group). The watch is a separate device and syncs over `WatchConnectivity` instead (§2.5), not by reading these keys.
- **Testable** — strategies are swappable via `withDependencies` in `TestStore` tests
- **No schema migration ceremony** for simple model changes — `Codable` round-trips handle it
- **Lighter** — no `ModelContainer` lifecycle, no SQLite layer for the data volumes Pixfin needs

### 5.2 Sync strategy — IMPLEMENTED (RELEASE only)

CloudKit sync is built and verified on device. The hard requirement it meets: a user who deletes the app and reinstalls on the same Apple ID recovers their tank state, gallery roster, days-active set, and difficulty-ramp ordinal. It runs in **RELEASE only** — DEBUG persists the same slices locally (App Group `.dev` container) and never touches the network (Conventions §8.1). The `MirroredValue` schema is deployed to Production. Still open: continuous account-state observation (§5.2.4) and a sync-status UI surface — both optional polish; the sync itself works without them.

#### 5.2.1 What needs CloudKit (irreplaceable user data)

These slices don't re-derive from anywhere — losing them on reinstall is real data loss. All five below are **mirrored** (RELEASE) via `.cloudKitMirroredFileStorage`:

| `@Shared` key | Status | Why irreplaceable |
|---|---|---|
| `currentTank` | mirrored | In-progress tank state - creature name + species, colour morph, day counter; cannot be reconstructed |
| `galleryRecords` | mirrored | Lifetime creature roster, names, per-tank stats — the user's emotional payload |
| `daysActive` | mirrored | Set of calendar days with tracked activity; drives the "Days active" stat |
| `lifetimeTanksStarted` | mirrored (moved appStorage → file) | Tank-ordinal counter; loss would reset the §3.7.1 difficulty ramp |
| `planStartedOn` | mirrored | The day the walking plan started, which the Progress tab measures the plan from; loss would start the plan over from the day of the reinstall |

`userSettings` (units, notification toggles) and `soundEnabled` are user *preferences* that are **not yet mirrored** (a follow-up). They're local appStorage today; losing them on reinstall just resets preferences, not progress.

#### 5.2.2 What does NOT need CloudKit (Apple-owned sources of truth)

These re-derive automatically from sources Apple already ties to the user's Apple ID — no mirroring needed, redundant work if we did:

| `@Shared` key | Source of truth | Behavior on reinstall |
|---|---|---|
| `currentLifetimeSteps` | HealthKit | Reads from HealthKit on first auth-grant after reinstall — cumulative count is accurate |
| `iapEntitlements` | StoreKit | Restored via `Transaction.currentEntitlements` and the paywall's "Restore Purchases" (Features §3.16) |

#### 5.2.3 Mechanism: `CloudKitMirroredFileStorageKey` (wraps fileStorage, mirrors to the private DB)

`CloudKitMirroredFileStorageKey<Value>` (`AppDependencies`) is a custom `SharedKey` that **wraps a `FileStorageKey`** for all local read/write/subscribe and fire-and-forgets a mirror on each `save` through `CloudSyncService`. The RELEASE retrofit is the one-line swap the design promised:

```swift
// DEBUG:   .fileStorage(url)
// RELEASE: .cloudKitMirroredFileStorage(url, recordName: "currentTank")
```

Key identifiers and data shapes are unchanged, so reducers, views, and tests are untouched. **Storage shape:** one CloudKit record type `MirroredValue`, one record per slice (recordName = the slice name), a single `data` field holding the slice's JSON blob (~1 KB — far under the 1 MB record limit; no per-model field mapping). The local file is always the source of truth for reads, so the app stays fast and fully offline-capable; the mirror is best-effort (a dropped push retries on the next write or the next launch restore).

#### 5.2.4 `CloudSyncService` + `CloudSyncFeature`

`CloudSyncService` (`@Dependency` per §2.4) wraps the CloudKit private DB with a deliberately tiny surface — `accountStatus()`, `upsert(recordName:data:)`, `fetch(recordName:)`. Its DEBUG `liveValue` is a `Noop` so dev never hits the network. `CloudSyncFeature` (`AppRoot`, no UI, mounted by `AppFeature` like HealthSync/WatchSync) drives the read side. What's built:

- **First-launch restore** ✅ — on launch, if iCloud is `.available`, each locally-*empty* slice (`currentTank == nil`, `.isEmpty`, `== 0`) is fetched and seated. A non-empty local slice is the freshest copy and is **never overwritten**, so a partial restore or a re-login can't clobber progress.
- **Mirror writes** ✅ — the `CloudKitMirroredFileStorageKey` fire-and-forgets an `upsert` on every save; best-effort, UI never blocked on the network.
- **Account gate** ✅ — a one-shot `accountStatus()` check gates the launch restore.
- **Conflict resolution** ✅ — last-write-wins (`serverRecordChanged` → overwrite the server record); safe for the single-user / one-device-active profile.

**Not yet built (optional polish):** *continuous* account observation (`CKAccountChanged` mid-session) — today it's the one-shot launch check; and a **sync-status UI surface** (Settings row / offline banner) — sync is silent today. The app works fully locally without either. Real-time cross-device push (CKSubscription) is intentionally out of v1 scope — it's mirror-on-write + restore-on-launch.

#### 5.2.5 CloudKit constraints we accept

- **Free tier: 1 GB CloudKit private DB shared across all of the user's apps + photos.** The §5.3 metadata-only rule keeps a 30-year power-user gallery under ~4 MB — comfortably inside the tier even when shared with a heavy photo library.
- **Per-record size limit: ~1 MB.** Well above our ~1 KB target per gallery record. Pixfin will not approach this limit by design.
- **No public DB, no shared DB.** Pixfin has no social surface (Features §1) — only the user's private DB is touched.
- **CloudKit is Apple-account-tied.** A user signed out of iCloud loses sync entirely; their local data still works but won't replicate. Surface this state honestly in the UI rather than failing silently.
- **No CloudKit dashboard schema migrations once shipped.** The schema set in v1 is durable; field additions are safe, removals require a new record type. Plan accordingly when designing the gallery record (~5.2.6).

#### 5.2.6 Apple Developer Program prerequisite

CloudKit capability requires a **paid Apple Developer Program membership** ($99/year) — it is **not** available on Personal Team / free signing. The App Group capability (`group.app.rjlabs.pixfin`, used today by HealthSync's widget-targeted shared storage) already gates on paid membership, so anyone running this codebase past initial compilation is already enrolled.

For CloudKit specifically:
- The App ID has the iCloud capability enabled, and the CloudKit container `iCloud.app.rjlabs.pixfin` is provisioned alongside the App Group. One container — CloudKit's built-in Development/Production environments handle dev vs prod, so there's no `.dev` suffix like the App Group has.
- The CloudKit entitlement lives on the **iOS app target only** (`App/Configs/Pixfin.entitlements` — container identifier + the `CloudKit` service). The widget and watch read the App Group snapshot file / WatchConnectivity, not CloudKit, so they don't need it.
- Test devices and simulators must have an iCloud account signed in for the sync paths to exercise.

Code that imports `CloudKit` and references the schema compiles without enrollment. Signing the build with the entitlement and running it against the live container does not — both simulator and device require the entitlement to be valid.

Either Individual or Organization enrollment unlocks CloudKit. Organization is preferred for the App Store seller line ("RJLabs" rather than a personal name) but takes 2+ weeks (D-U-N-S Number prerequisite). Individual is ~1–2 days; account transfer to an organization later is possible but messy. Either path gates the same capability.

#### 5.2.7 Sequencing — DONE

CloudKit landed after `ProgressionFeature` + `GalleryFeature`, as planned, so the gallery record shape was settled first and the schema was informed by real data. The build was additive — the engine + custom key first (changing nothing), then the RELEASE key retrofit + the `CloudSyncFeature` restore — so DEBUG behavior never changed and most of it is DEBUG-compile-checked; only the RELEASE `#else` key branches are RELEASE-only-compiled (verify with a Release build). Verified on a real device (writes mirror — visible as ~28 KB in iOS Settings → iCloud → pixfin; restore wired), and the `MirroredValue` schema is deployed to Production. Commits: `Add CloudKit sync for the RELEASE persistence slices`, `Mirror lifetimeTanksStarted to CloudKit`.

### 5.3 Creature gallery rule: metadata only, sprite-atlas re-render, no thumbnail cache

**Each archived tank is a ~1 KB JSON record** (theme ID, journey ID, creature name + species, completion stats, randomization seed, a `dailyEffort` per-day steps series for the §3.9 per-tank breakdown - a handful of small structs, so a 5-10-day tank adds only a few hundred bytes and the record stays well under 1 KB - plus an always-empty `decorPlacements` slot - decor deferred per Features §3.13). **The gallery cell renders only the matured creature sprite at ~80×80 px against a theme-tinted backdrop, drawn from the bundled sprite atlas - never persisted as an image asset.** Full tank scene composition happens only on demand inside `CreatureDetailView` (per Features §3.9), gated behind a tap.

**Journeys follow the same by-id rule.** `Tank.journeyID` and `GalleryRecord.journeyID` are stable string references; the actual `Journey` / `Keyframe` / `ParticleConfig` data lives in `BundledJourneyRepository`'s in-app catalog (see Features §3.8.1). A "re-render this tank" path inside `CreatureDetailView` reads the journey at render time from the catalog, so a v1.2 visual upgrade to the same journey id automatically benefits older archived tanks without any user-storage churn. The tradeoff is the **permanent registry rule**: once a journey ships and a tank references it, the catalog entry must remain in the bundle forever (retire by removing it from the picker, never by deleting it). Catalog entries are tiny — seventeen journeys are ~4 KB total — so the bundle-size cost of permanence is negligible.

**Per-tank bar density is snapshotted, not derived.** `Tank.growthSegmentsPerBar` (= the species's growth-stage count **minus one** - one segment per stage transition, so the bar fills exactly when the creature reaches its terminal stage; persisted under its original key, `waterSegmentsPerBar`, from when the water bar carried it) and `Tank.stepsSegmentsPerBar` (= the journey's segment count) are captured into the `Tank` at creation and immutable for the tank's life. The same fields live on `GalleryRecord`. The reason is the same as for `journeyID`: the bundled catalog can ship revisions (e.g., v1.2 ships a 6-stage jellyfish where v1.0 had 5), but the user's in-flight tank - and any archived gallery record - must keep rendering through the segment density it was created with. Recomputing `species.stageCount - 1` at render time would change the segment count of a tank mid-flight whenever the catalog ships a stage revision, breaking the user's bar UI. Snapshotting the count locks the contract.

**`Tank.dailyWaterLogCap` and `Tank.highestStageIndexReached` were both removed, and the removal is safe for a reason worth writing down.** The cap was a per-day progression cap; the floor was the furthest stage a creature had reached, held under the stage it was drawn at. Both went when the creature was made to follow its bar in both directions (Features §3.7.1).

**Removing a key is safe where renaming one is not.** The decoder ignores keys it does not recognise, so every 2.2.x tank on disk and in iCloud - all of which carry both fields - still decodes; they are simply dropped on the next save. A rename would instead read every existing tank as *missing* the field, which is why `growthSegmentsPerBar` still persists under its original `waterSegmentsPerBar` spelling. `TankTests.retiredKeysDecodeAndAreDropped` pins both halves.

**The floor was the one snapshot that protected *progress* rather than rendering**, which is what made dropping it a product call rather than a cleanup: the credited stage was derived, so without a stored floor a step count that comes down redraws the creature lower. That is now the intended behaviour, and Features §3.7.1 records what it costs.

**The cap is the one of the two that never did anything on a device.** It shipped and was written to tanks, but only the retired-water migration ever *read* it, and that migration was removed before it shipped - so the field spent its whole life as a value nothing consumed. The floor is the opposite: it shipped 2026-09-05 and has been raised on every stage advance since, which is why removing it is a visible change and removing the cap is not.

This is the architectural rule that keeps a paid user's lifetime gallery storage trivial:

| Pace | 1 year | 10 years | 30 years |
|---|---|---|---|
| Standard pace (10-day tank, ~36/year) | 36 KB | 360 KB | 1.1 MB |
| Power user (5-day tank, ~73/year) | 73 KB | 730 KB | 2.2 MB |
| Extreme outlier (3-day tank, ~120/year) | 120 KB | 1.2 MB | 3.6 MB |

A 30-year extreme power user fits in ~4 MB — smaller than a single phone photo, well within CloudKit private-DB and fileStorage limits.

**The rule is non-negotiable.** Caching thumbnails (say 100 KB × 365 tanks/year) would put a 10-year paid user at ~360 MB — uncomfortable in the CloudKit free tier (1 GB shared with all of the user's apps + photos). When someone later asks "can we cache the gallery thumbnails to make the list scroll faster?" — the answer is **no**: re-render via SwiftUI Canvas + `Image(decorative:)` lookups against the bundled sprite atlas. Sprite atlases live in the app bundle (download size, not user storage), so per-user storage stays at the metadata-only floor. Use `.task(id:)` + an in-memory `LRUCache` if scroll performance becomes an issue — *in-memory*, never on-disk.

Apply the same rule to the `currentTank` snapshot — the widget reads the metadata record from the App Group container and renders its preview via SwiftUI Canvas, not via a cached PNG (the watch renders the equivalent from its `WatchConnectivity` snapshot, §2.5).

**Runtime memory rules (RAM-side companion to the storage rule):**

The creature gallery is unbounded for paid users — no cap on how many creatures they can accumulate over years. Without discipline a 10,000-record gallery could blow past device RAM through any of the anti-patterns below. The rules:

1. **Use `LazyVGrid` / `List` for the gallery grid.** SwiftUI only instantiates cells currently scrolled into view; off-screen cells deallocate. A 10,000-creature gallery has the same cells-in-memory cost as a 12-creature gallery (~12–20 visible at once). **Never** use `ScrollView { VStack { ForEach … } }` for the gallery — that's eager instantiation and would balloon RAM linearly with creature count.
2. **Reference the bundled sprite atlas; don't copy.** Every cell does `Image(decorative: atlas.creatureSprite(.betta))` — a reference to the once-loaded atlas asset, not a per-cell `UIImage` allocation. The atlas is shared across the active tank scene + gallery + widget + watch. 10,000 visible creatures would still be one atlas in memory.
3. **Don't cache rendered cells.** The gallery cell renders one sprite + a gradient backdrop + text — there's nothing complex enough to cache. If profiling later shows a real scroll-FPS issue, the answer is an in-memory `LRUCache` bounded to ~50 entries — *never* on-disk, and never per-record.
4. **Lazy-load records from `@Shared(.fileStorage)`.** The gallery reads from disk only when the Gallery tab is opened, not eagerly at app launch. `swift-sharing` defers reads until the `@Shared` property is accessed; honor that by gating the gallery view behind tab activation.
5. **Don't decode every record into `UIImage` upfront.** Records are ~1 KB JSON each; keep them as decoded `Codable` structs in memory (cheap), and let `Image(decorative:)` resolve sprites on demand at render time.

Together with the storage rule, these keep a 30-year power user's gallery under **~12 MB total runtime RAM footprint** regardless of creature count: ~1 MB metadata + ~5–10 MB shared sprite atlas + ~1 MB visible cells.

Anti-patterns to recognize and reject in code review:

| Anti-pattern | RAM at 10k records | Why it's wrong |
|---|---|---|
| Cache rendered `UIImage` per creature thumbnail (80×80 @3x = 240×240 × 4 bytes ≈ 230 KB) | **~2.3 GB** | Cell render is trivial; atlas reference is enough |
| Eager grid (`ScrollView { VStack { ForEach } }`) | ~50–500 MB depending on cell complexity | `LazyVGrid` is the only correct API here |
| Composite full tank scenes per cell | Unbounded | Already rejected in the gallery reframe; creature-only cells avoid this |
| `@State` holding all decoded records as `UIImage` | ~2.3 GB | Decode on demand via atlas, not at load time |

### 5.3.1 Creature image asset-catalog convention

Every creature image — growth-stage sprites, the hero card, and the (future) real-world photo — uses a strict, code-enforced name derived **purely from `Species.id`**. Get it wrong and the resolver silently falls back to an SF Symbol.

- **A new species needs strings in *three* catalogs, and the third is the one that gets forgotten.** `Encyclopedia.Species.<id>.*` (11 keys, the entry's prose) and `Tank.Species.<id>` (the possessive interpolated into the completion subtitle) are obviously missing when they are missing. **`Species.<id>.Name` in `SharedUI` is not** - it is one short string, it lives in a third catalog, and it is the *canonical* display name every labelling surface renders through `displayNameText`: the species picker, the gallery caption, the share cards, the watch and the widget. Unlike a sprite it has **no fallback** - `Text(LocalizedStringKey(...))` draws the raw key - so a species missing it appears on screen as literally `Species.sea-pig.Name`. Both Deep Sea additions shipped that way for exactly one commit. `SpeciesDisplayNameTests` now iterates the bundled catalog and fails on a missing one, probing with two sentinel defaults rather than against `displayName`'s title-cased fallback (which would silently pass for any species whose English name *is* its title-cased id, `blobfish` → "Blobfish" among them).
- **Single source of truth — ids, verbatim.** `Species.id` and `GrowthStage.id` are both **kebab-case and used as-is** — no transform, no `imageAssetName` override (that field was removed). The id *is* the asset prefix, the folder name, the localization-key segment, and the analytics value, spelled identically everywhere: `goldfish`, `octopus`, `gulper-eel`, `blue-tang`, and stages `hatchling`, `sub-adult`, `young-medusa`, `glass-eel`.
- **Three asset kinds.** Hero + stage sprites live in `CreatureArt` (`Packages/CreatureArt/Sources/CreatureArt/Resources/Assets.xcassets/<id>/`); the real-world photo lives in `Encyclopedia`'s catalog (`Sources/Encyclopedia/Resources/Assets.xcassets/`) — see the photo bullet + Location rationale:
  - `<id>-hero` — stylized "card" image (Encyclopedia cell + detail, species picker, gallery, share). One per species. In `CreatureArt`.
  - `<id>-<GrowthStage.id>` — one growth-stage sprite per stage, for the SpriteKit tank scene. In `CreatureArt`. **There is no size cap, and an earlier claim here that stages were capped at a 512px long edge was simply false** — the shipped sprites run 1024–2132px on the long edge, which is why the catalog reached ~115MB. The cap is not what keeps the watch under its limit; not shipping the catalog to the watch at all is (see the Location rationale).
  - `<id>-photo` — real-world photograph for the Encyclopedia educational layer (§3.14). Shipped for the 14 marine species; Satoyama's 7 are pending. **Lives in `Encyclopedia`'s bundle, not `CreatureArt`** (see Location rationale): it's encyclopedia-only, so keeping it out of the shared catalog keeps the ~15MB of photos off every other target.
  - `hero` and `photo` are **reserved tokens** — no growth-stage id uses them, so a stage sprite never collides with the card/photo.
  - **A purchased colour morph (Features §3.7.1) adds its variant id as an infix**, on the same derive-from-the-id rule: `<id>-<variant>-<stage>`, `<id>-<variant>-hero` and `<id>-<variant>-photo` - e.g. `goldfish-shubunkin-mature`. `Species.assetName(_:variant:)` takes the variant as a **defaulted parameter** rather than a new `CreatureImageKind` case, because enum associated values cannot carry defaults and a case would have to be pattern-matched at all twenty-odd call sites that only ever want canonical art. The photo variant follows the species photo into `Encyclopedia`'s bundle; without one the morph entry (Features §3.14) falls back to the morph's own terminal-stage **sprite**, never to the species photograph, so no page is ever headed by the wrong-coloured animal. **That is the opposite fallback direction to the sprites', deliberately** - `uiImage(_:variant:)` falls back to the canonical art because a half-delivered morph should still look like the animal, where a photograph of a different variety contradicts the entry it heads.
  - **A missing variant imageset falls back to the CANONICAL sprite, never to `symbolPlaceholder`.** A half-delivered morph should look like the species, not like missing art.
  - **The offer is gated on `Species.resolvesEveryStage(variant:)`**, which probes the variant names directly rather than going through `uiImage` (which falls back, and so would report every variant as complete). That gate is what lets the morph catalog ship ahead of its art: the app can never sell a creature it cannot draw, and the art delivery lights the offer up with no code change. It is this section's "never hand-keep a list of what is on disk" rule applied as a runtime check rather than a maintained array.
  - **`CreatureSpriteKey` carries the variant too, and that is not cosmetic.** Both glance push paths dedupe on that string - the widget write guards on the cached key, the watch transfer on the outbox key - so a key that ignored the morph would produce **no write at all** for a user whose previous tank was the same species at the same stage, and the home screen and the wrist would keep drawing the un-morphed creature indefinitely. The nil-variant branch must keep producing exactly `<species>-<stage>`: those are the App Group cache keys already on shipped devices.
  - **One surface stays canonical on purpose**, and it is not the one you would guess. `TankScene`'s `fartVentOverrides` lookup uses `assetName` as a **dictionary key** rather than a render, and vent position is anatomy that a colour morph shares - passing the variant there would silently drop every override for a morph creature. **The gallery grid cell used to be the second exemption and no longer is** - see §3.9: keeping it canonical protected what the cell *counts*, which a morph never touched, at the price of showing a user an orange goldfish when the only one they ever raised was a Shubunkin. Example: `gulper-eel` + stage `sub-adult` → imageset `gulper-eel-sub-adult` in folder `gulper-eel/`. The betta is `betta` everywhere (`betta-hero`, `betta-hatchling`, …); the old `siamese-fighting-fish` prefix is gone.
- **Location rationale — `CreatureArt`, a resource-only target of its own.** Not the app target's `App/Resources/Assets.xcassets` (icon / launch / global tokens only, §4.1), and not a feature bundle (a leaf like `Encyclopedia` is unreachable from `Tank` / `Gallery` / Widget). **It lived in `SharedUI` until the catalog broke the watch upload, and that is the lesson worth keeping: an SPM resource bundle is copied into *every product that links its target*, so putting 115MB of art in the one target everything depends on shipped it four times in a single archive** — the app, the widget extension, the watch app, and the watch complication, 93MB compiled apiece. `PixfinWatch.app` reached **213MB against App Store Connect's 75MB ceiling** for a watchOS variant (error 90389), 186MB of which was this catalog carried twice, and the whole `Pixfin.app` archive was 454MB of which 372MB was the same four copies. Two rules follow, and neither is optional:
  - **Exactly two things link `CreatureArt`, and neither is `SharedUI`.** `Root` ships it in the iOS app; `AppTesting` ships it into the 21 test bundles that link it (`AppDependenciesTests` declares it directly, `RootTests` inherits it via `Root`). **Nothing reaches it transitively** — which is the whole mechanism, because `SharedUI` is linked by every product, so while *it* depended on the catalog the catalog went everywhere. `SharedUI.Species.uiImage` now locates the bundle **by name at runtime** (`CreatureArtBundleLocator`, searching `Bundle(for:).resourceURL` then `Bundle.main`) and needs no link at all, so linking became a statement about *which product ships the art* rather than which code may call it. The **watch app, the watch complication and the iOS widget extension link none of it** and render their one sprite from `CreatureSpriteCache` (§2.5, §7). For the watch that is not an optimisation but the only option — one copy is 93MB against a 75MB ceiling, so no amount of sharing would fit.
  - **The cost is that the dependency is no longer compile-time checked.** A new target that renders sprites and forgets to ship the catalog gets silent placeholders, not a build error. `SharedUITests/CreatureSpriteAtlasTests` and `AppDependenciesTests/CreatureSpriteResolutionTests` are the guard: they assert every shipped species resolves every stage, so a test bundle that stops carrying the art fails loudly.
  - **A dynamic framework does not deduplicate resources**, which is worth recording because it looks like the obvious fix and was tried in two forms:
    - **`type: .dynamic` from inside the root package does not build at all.** `SharedUI` depended on `CreatureArt` as a sibling *target*, **target dependencies within a package are always linked statically**, so the target was absorbed into `Root` before anything could ask for it dynamically — and linking the product explicitly on top of that fails outright with *"Swift package target 'CreatureArt' is linked as a static library by 'Pixfin' and 'CreatureArt', but cannot be built dynamically because there is a package product with the same name"*. Nothing inside a package can depend on its own package's *product*.
    - **Moving it to a local sub-package makes the dynamic build succeed, and it still saves nothing.** **Xcode copies an SPM resource bundle into every product that links the target, whether the linkage is static or dynamic** — a framework shares *code*, not resources. Measured on the resulting build: `CreatureArt.framework` came to **380KB** while `CreatureArt_CreatureArt.bundle` was duplicated at **93MB** into both `Pixfin.app` and `PixfinWidget.appex`, exactly as before. It also broke every test bundle: `Bundle.module` looks in `Bundle.main.resourceURL` then `Bundle(for: BundleFinder.self).resourceURL`, and with the code in a framework the second path resolves to `CreatureArt.framework/`, which holds no resources — so `SharedUITests` trapped with *"unable to find bundle named CreatureArt_CreatureArt"* even though the bundle was sitting inside the `.xctest`. It works in the app only because `Bundle.main` there *is* the product carrying the resources.

    So the product is **static**, and the second iOS copy was removed the only way it can be: by having fewer products link the target, per the rule above. **The generalisable lesson: a framework shares code, not resources.** When the resources are what's big, linkage is the wrong lever entirely.

    *(Moving `SharingService` and the three creature share cards into `CreatureArt` was the first plan and is impossible: those cards need `SharedUI`'s glass and theme helpers, so the sub-package would have to depend on the root package, which already depends on it. The runtime lookup avoids the cycle by removing the compile-time edge instead of relocating it.)*

  **The one exception is `-photo`:** used only by `Encyclopedia`'s detail screen, so it lives in `Encyclopedia`'s own bundle (resolved via `Species.encyclopediaPhoto()`), keeping ~15MB of photos out of every other target. **`SharedUI` keeps the colorsets and String Catalogs** — 76 `.colorset` entries totalling ~304KB, which the watch does need and which cost it nothing.
- **Single *universal* idiom** image (no @1x/@2x/@3x buckets), transparent background, mode-invariant (per the §3.4 audit exception — excluded from the Light/Dark requirement).
- **Resolver — `SharedUI` (photos: `Encyclopedia`).** `Species.assetName(_ kind: CreatureImageKind)` (`CreatureImageKind` = `.hero | .photo | .stage(GrowthStage)`) is the single place that builds the name; `Species.image(_:) -> Image?` and `uiImage(_:) -> UIImage?` resolve it against `CreatureArt`'s bundle, returning `nil` when the imageset hasn't shipped so the caller falls back to `symbolPlaceholder`. **The resolver itself stays in `SharedUI` so no call site had to change when the catalog moved** — only the bundle it reads did. **On watchOS it returns `nil` for everything**, because `CreatureArt` is not linked there; that is a deliberate answer rather than a missing-asset signal, and every call site already had the placeholder fallback that makes it safe. **`.hero` and `.stage` resolve from `CreatureArt`; `.photo` files moved to `Encyclopedia`**, so `SharedUI.image(.photo)` now returns `nil` and `Encyclopedia` resolves photos itself via `Species.encyclopediaPhoto()` (same `<id>-photo` name built by `assetName(.photo)`, resolved against `Encyclopedia`'s own `Bundle.module`). `CreatureSpriteAtlas.spriteImage(for:stage:)` just delegates to `uiImage(.stage(_:))`. `SharedUITests` and `AppDependenciesTests/CreatureSpriteResolutionTests` assert every shipped species resolves every stage; the `Encyclopedia` species-detail snapshot tests cover photo resolution from the new bundle.
- **Ids are frozen post-ship.** `Species.id` / `GrowthStage.id` are snapshotted by value into persisted `Tank` / `GalleryRecord`s and emitted as analytics parameter values, so they obey the same permanent-registry rule as `Journey.id` — never change an id once a species ships. The kebab spelling was finalized pre-launch so it never has to.
- **A stage's localization key is not frozen, but moving one takes a decode step.** The species is persisted by value, keys included, so re-pointing a stage in the catalog alone reaches only creatures started afterwards: a running tank and every archived record would keep the old name for good. `Species.repointedStageKeys` maps the moved stage onto its new key when a tank or record decodes, and `SatoyamaCatalogTests` checks that table against the catalog so the two cannot disagree. Its one entry so far is the genji firefly's `larva` (3.0.0, Stack §3.3).
- **Morph art is drawn, photographs included.** The fifteen colour morphs (Features §3.7.1) ship **85 imagesets** - a sprite per growth stage plus a hero, per morph - and a photograph each in `Encyclopedia`. They shipped first as placeholders recoloured from each species' canonical art, and drawn art replaced every one between 8 and 11 September 2026; the three ladders were redrawn on 27-28 September and the morph heroes on 1 October. The placeholders were real files that resolved on purpose: `resolvesEveryStage` is what gates the offer, so placeholder art let a morph ship, and be exercised end to end, before its drawn set existed.

  **If a morph ever needs placeholder art again, the generator is in git** (`git show 5ae598b:tools/generate_morph_placeholders.py`; it covers the guppy only, and was removed on 2026-10-07 once nothing was left for it to do). Run without `--dry-run` it writes straight into the catalog, so it overwrites drawn art. The guppy is why it was tracked: both of its first placeholders shipped **corrupt**, each with its caudal half replaced by magenta scanline garbage, and nothing catches that - `resolvesEveryStage` asks whether an imageset resolves, never whether it is right. Three things in it are worth not re-deriving. It **measures the caudal peduncle per sprite** (the narrowest column between 15% and 50% of the fish's length) rather than splitting at a fixed fraction, because a guppy's fan is a quarter of the newborn and a third of the mature. It drives tone from **V = max(r,g,b)**, never luma, which weights blue at 0.114 and took a saturated blue body near-black on the betta round. And it **authors in HSV but mixes in RGB**: interpolating a hue takes the shortest way round the wheel, and the shortest way from olive to blue runs through green, so a half-strength Japan Blue came out with a green band down it and a half-black-red grew a yellow seam where its red tail met its black body. The art contract every morph satisfies is in Features §3.7.1: identical body, fins, pose and on-screen size; **pigment and pattern only**; legible at ~40pt; and developing across the stages rather than switching on at the terminal one. **Drawing or redrawing one is §5.3.3**, which takes a single `morph-id` and repaints that species' canonical sprites rather than redrawing them.
- **Status: complete.** **All 32 species ship the full asset set** - a stage sprite per growth stage plus a `-hero` card in `CreatureArt`, and a `-photo` in `Encyclopedia`. That is 185 imagesets, every one of which resolves, and no shipped species renders a placeholder on any surface. *(This supersedes a long run of per-theme "art is outstanding" notes that stood here: Satoyama's 33 stage sprites, Amazon's 38, and the four later additions to Tropical Reef and Deep Sea have all landed, and the reasoning those notes carried is compressed into the two bullets below.)*
- **The `symbolPlaceholder` fallback stays, and it is defensive again rather than load-bearing.** `Species.image(_:)` returns `nil` for an imageset that has not shipped and every call site falls back to the species' SF Symbol, so **a theme can ship playable before its art exists**. That is exactly what Satoyama and Amazon did, for weeks. Journey audio has the same property: a missing `<journeyID>.m4a` resolves to silence rather than crashing, so a theme can ship audible-later too. Keep both. The rule that travels with the field is **choose the symbol per silhouette, never `fish.fill` for everything**, which is what produced `tortoise.fill` for the pond turtle, `ladybug.fill` for the firefly, `ant.fill` for the two arthropods, `oval.fill` for the sea pig, `diamond.fill` for the ray and `bolt.fill` for the electric eel. A grey glyph that is at least the right *shape* reads as art in progress; a fish standing in for a frog reads as a bug.
- **The two hand-kept "which species have art" lists are gone. Do not reintroduce them.** `MockGalleryRepository.unillustratedSpeciesIDs` (which fed an `illustratedSeed` filter meant to keep grey glyphs off marketing surfaces) and `CreatureSpriteResolutionTests.shippedSpeciesIDs` were both a hand-maintained mirror of the filesystem, and both drifted **in opposite directions at the same time**. The first still named eleven species as art-less that had shipped art, so the filter was quietly dropping *finished* creatures out of the dev gallery and the App Store deck, the precise opposite of its purpose. The second still named only 21, so the resolution suite had stopped checking a third of the catalog. Both tests now iterate the bundled catalog with **no allowlist at all**, which is the shape that cannot go stale. **The generalisable rule: never keep a hand-written list of what is on disk. Iterate the catalog and let the filesystem answer.**
- **Generation pipeline:** stage sprites are produced via GPT Image 2 (see project memory `feedback_gpt_image_2_for_stage_sprites.md` — NOT the Flux/LoRA path), background-cleaned, and dropped into `…/Assets.xcassets/<id>/<id>-<token>.imageset/` under the exact contract name. No code change needed when assets land. **The full working prompt is §5.3.2** — it carries the dimensions, the compression pass and the paths, so drive a new species from that rather than from this paragraph. **A colour morph is §5.3.3 instead** - a different shape of job, because the anatomy is already settled and only the pigment is open.

### 5.3.2 Creature asset generation prompt

The prompt below generates a complete asset set for one species: every lifecycle sprite, the hero card, and the Encyclopedia photograph. It is the operational companion to §5.3.1, which defines the naming contract this prompt has to satisfy.

**Three numbers in it are measured rather than chosen**, and each has a section of this document behind it. Sprites land between 1024 and 1280 px on the long edge because the largest a stage sprite is ever drawn is roughly 1142 px, on a 13-inch iPad during a tap reaction on a completed tank. Heroes are 512 x 512 because their biggest consumer is the creature-naming preview at 96 pt, which is 288 px on the largest iPhone and 192 px on iPad. And the compression step is `pngquant` before `oxipng`, because a lossless-only pass produces a byte-identical `Assets.car` and therefore saves nothing in the shipped app - measured with `actool`, 113.64 MiB of source became 107.46 MiB while the compiled catalog stayed at exactly 92.53 MiB.

**Keep this section as the source of truth.** A copy on someone's desktop drifts the moment a path or a cap changes, and both have changed once already: the catalog moved out of `SharedUI` into its own package, and the hero size halved.

````markdown
Generate the complete creature asset set for this project.

CREATURE: [Creature name]

Workspace:
- /Users/rokas/Projects/RJLabs.iOS.Pixfin

Use the image-generation skill and complete the entire workflow without stopping after one stage. Do not ask me for stage names, filenames, species details, or asset dimensions when they can be discovered from the repository. Only ask if an unavoidable tool limitation blocks completion.

Goal:
- Generate every missing lifecycle sprite.
- Generate the simple hero asset.
- Generate the photorealistic Encyclopedia asset.
- Correct existing creature assets if they contradict the Encyclopedia or established asset styles.
- Do not commit unless I request it separately.

1. Discover the creature configuration

Find the creature in the repository and determine:

- Its kebab-case species ID.
- Its exact scientific species.
- Its complete ordered list of growth stages.
- Existing assets and missing assets.
- Any relevant asset README or repository instructions.
- The established `Contents.json` structure used by neighboring imagesets.

Use `SpeciesRepository.swift`, the creature models, and existing asset catalogs as the source for IDs and stage names. Never invent additional lifecycle stages merely to reach a particular count.

Expected locations:

- Stage sprites:
  `Packages/CreatureArt/Sources/CreatureArt/Resources/Assets.xcassets/<creature-id>/<creature-id>-<stage-id>.imageset/`

- Hero:
  `Packages/CreatureArt/Sources/CreatureArt/Resources/Assets.xcassets/<creature-id>/<creature-id>-hero.imageset/`

- Photorealistic Encyclopedia image:
  `Sources/Encyclopedia/Resources/Assets.xcassets/<creature-id>-photo.imageset/`

The sprites and hero live in `Packages/CreatureArt`, a local sub-package holding the art catalog and nothing else. It is deliberately separate: an SPM resource bundle is copied into every product that links its target, and while this catalog lived in `SharedUI` it shipped four times per archive and pushed the watch app past App Store Connect's 75 MB limit. Only `Root` and `AppTesting` link it. Do not move art back under `Sources/SharedUI`, and do not add `CreatureArt` as a dependency of `SharedUI`, `Widgets`, `WatchUI` or `WatchComplications`.

The Encyclopedia photo stays in `Sources/Encyclopedia` because only the species-detail screen uses it, which keeps roughly 10 MB of photographs out of every other target.

Preserve unrelated user changes.

2. Read the Encyclopedia before generating sprites

Before generating any lifecycle sprite, read the creature's complete Encyclopedia entry, including:

- Description
- Anatomy
- Coloration and markings
- Habitat
- Behavior
- Diet
- Size
- Lifecycle or stage descriptions
- Sex-specific differences
- Relevant facts
- Relevant localized variants if they contain additional anatomical wording

Build an internal checklist for each lifecycle stage: anatomy, appendage counts, proportions, eye form, coloration, transparency, markings, and developmental changes.

The Encyclopedia is the source of truth. If a sprite contradicts it, fix the sprite. Do not rewrite the Encyclopedia to accommodate an incorrect generated image unless I explicitly request a content change.

Pay particular attention to singular versus paired anatomy, appendage counts, fin or limb development, eye structure, tail structure, sex-specific coloration, and whether a feature is present at that stage.

3. Generate every lifecycle sprite

Process every configured growth stage in order. Do not stop after the first successful stage.

For each stage:

A. Generate a real-world baseline reference first

Generate a scientifically credible photorealistic or microscopy-style image of the exact species at that exact developmental stage.

The baseline must:

- Creature should be facing right.
- Show the entire animal clearly.
- Present the angle that best explains its anatomy.
- Use correct proportions, appendage counts, eye structure, markings, coloration, and transparency for that stage.
- Avoid invented anatomy and generic substitutes from related species.
- Be useful as an anatomical reference, not as a dramatic promotional image.
- Have no text or labels.

Inspect the baseline before proceeding. Keep these baseline images as temporary generation references; do not add them to the shipping asset catalogs.

B. Generate the cartoon sprite from the baseline

Use the stage's real-world baseline as the main subject and anatomy reference. Existing approved sprites may be used only as style and progression references.

Sprite style:

A biologically accurate depiction of the exact species and stage, rendered as a smooth vector-gradient cartoon illustration on a fully transparent background.

The anatomy must remain accurate: correct proportions, species coloration, real markings, appendage counts, fins, limbs, eyes, body plates, tail structures, and stage-specific development. Only the rendering is cartoon. Do not turn the creature into a mascot and do not simplify, exaggerate, or invent anatomy.

Draw the eye as the real species has it: correct relative size, shape, iris color, pupil form, and stage-specific development. Do not add eyelids, eyebrows, lashes, expressions, or enlarged cute eyes. A single restrained white wet-looking specular dot is allowed.

Use no outline or contour stroke. Define the form through the silhouette, internal color shapes, and smooth shading.

Shade through hue rotation rather than neutral darkening:

- Shadows move toward the deeper, more saturated end of the creature's own color.
- Highlights move toward a pale, warm, desaturated tint.
- Avoid muddy gray or brown shading.
- Genuine dark markings are allowed only when the real species has them.
- Follow the animal's real countershading and natural surface structure.

Render scales, ridges, plates, suckers, rays, or skin patterns as restrained low-contrast tonal details that follow the body's curvature. Their density and scale must remain biologically credible. Translucent fins or appendages may use fine internal rays and pale trailing edges.

Use one soft light source from above and slightly in front.

Show the creature alive in a natural pose:

- Fish should normally use a full side profile facing right.
- Other animals should use the angle that best presents their defining anatomy.
- Use a subtle natural body flex.
- Keep fins or relevant appendages spread enough to be readable.
- The subject should nearly fill its trimmed canvas.

Do not draw:

- An outline, ink line, or contour stroke
- A cast shadow or drop shadow
- Water, scenery, bubbles, plants, rocks, or props
- Photorealistic textures
- A 3D-rendered appearance
- Mascot expressions
- Enlarged eyes
- Invented markings
- Incorrect or duplicated appendages
- Text, logos, borders, or watermarks

C. Prepare the sprite for the asset catalog

Each final lifecycle sprite must be:

- PNG
- Real transparency, straight (non-premultiplied) alpha
- Cropped to exactly 3 pixels of transparent padding around the nontransparent alpha bounding box
- After cropping, between 1024 and 1280 pixels on the long edge. Downscale anything larger; do not generate above 1280 and do not go below 1024.
- Compressed with the two-step pass in section C2 below
- Free from chroma-key halos or colored edge fringes
- Correctly named:
  `<creature-id>-<stage-id>.png`

On the size range: the largest a stage sprite is ever drawn was measured across every surface in the app. The binding cases are the SpriteKit tank scene on a 13-inch iPad, which holds the creature at 880 px at rest and peaks near 1142 px during a tap reaction on a completed tank, the portrait share card at 978 px, and the `systemLarge` widget on the largest iPhone at 966 px. Nothing exceeds roughly 1142 px, so 1280 leaves a comfortable margin and anything beyond it is pure waste. The existing catalog still contains files up to 2132 px from before this was measured; do not treat those as the target.

If you downscale, scale between a premultiply and an unpremultiply step. Scaling straight alpha bleeds the color stored under transparent pixels into the edges and haloes them:

```
ffmpeg -i in.png -vf "premultiply=inplace=1,scale=W:H:flags=lanczos,unpremultiply=inplace=1" -pix_fmt rgba out.png
```

C2. Compress the sprite the way the shipped catalog is compressed

Run both steps, in this order, on every sprite and hero:

```
pngquant --quality 85-100 --skip-if-larger --force --ext .png <file>
oxipng -o max --strip safe <file>
```

Both are Homebrew formulae (`brew install pngquant oxipng`).

`pngquant` is the step that matters. Xcode's asset compiler decodes and re-encodes every image, so a lossless-only pass produces a byte-identical `Assets.car` and saves nothing in the shipped app. This was measured with `actool`: lossless optimization took the source from 113.64 MiB to 107.46 MiB and left the compiled catalog at exactly 92.53 MiB. Color reduction does survive the re-encode, and quantizing the catalog took it to 49.66 MiB.

`--skip-if-larger` is doing real work, not decoration. It declines any file it cannot palettize at the quality floor, which is what protects gradient-heavy sprites from banding. 22 of the 185 shipped files came out of that pass still RGBA. If a new sprite is declined, that is correct; leave it RGBA and do not lower the quality floor to force it.

`oxipng` after `pngquant` does not change the shipped catalog size, but it does shrink the file committed to git, which is worth having given the catalog is binary and every version is kept forever.

Create or update its imageset and `Contents.json` by following the project's neighboring sprite imagesets.

Inspect every finished PNG visually against both its real-world baseline and the Encyclopedia checklist before moving to the next stage.

4. Check the complete lifecycle progression

After all sprites exist, review them together in stage order.

Verify that:

- Development progresses continuously and plausibly.
- Features appear only when biologically appropriate.
- Appendage counts do not change accidentally.
- Markings and adult coloration emerge at the correct stages.
- Larval transparency is preserved where appropriate.
- Juveniles are not merely scaled-down adults.
- Adjacent stages remain visually distinct.
- No sprite contradicts the Encyclopedia.
- The rendering style remains consistent across the complete set.

If anything contradicts the Encyclopedia or breaks the progression, regenerate or edit the sprite rather than changing the Encyclopedia.

5. Generate the hero asset

Inspect:

`Packages/CreatureArt/Sources/CreatureArt/Resources/Assets.xcassets/goldfish/goldfish-hero.imageset/goldfish-hero.png`

Use `goldfish-hero` as the controlling reference for hero detail density and construction. The creature's completed adult sprite may be used as the subject reference.

The hero must be dramatically simpler than the lifecycle sprites:

- Broad, smooth geometric shapes
- Strong silhouette at thumbnail size
- Very small, clean color palette
- Mostly flat fills with only extremely gentle gradients
- No outline
- No shell, scale, hair, plate, or limb micro-texture
- No fine spines, setae, veins, reflections, or tiny markings
- Only a few large defining markings
- Simplified secondary appendages
- No mascot expression, smile, eyebrows, or invented facial features

Retain only the creature's unmistakable major anatomy and identifying colors. Simplify the rendering, not the species identity. It should look as though it belongs directly beside `goldfish-hero`.

Final hero requirements:

- Transparent PNG
- 512x512
- Comfortable proportional padding comparable to `goldfish-hero`
- Centered, compact silhouette
- No background or shadow
- Compressed with the same two-step pass as section C2
- Correctly named:
  `<creature-id>-hero.png`

On 512: heroes were 1024x1024 until every consumer was measured. The largest is the creature-naming preview in the new-tank flow, a 120 pt frame with 12 pt padding, so 96 pt drawn, which is 288 px on the largest iPhone and only 192 px on iPad because iPad is scale 2. The paywall roster tiles, the species-picker card and the Encyclopedia list cell are all smaller. 1024 was 12.6x over-resolved by area with no surface using the headroom; 512 keeps a 1.8x margin. Generate at 1024 if the tool works better there, then downscale to 512 with the premultiplied scale above.

Create the matching imageset and project-standard `Contents.json`.

6. Generate the photorealistic Encyclopedia asset

Generate one real-world adult photograph of the exact species in the habitat described by the Encyclopedia.

The image must be:

- Genuinely photorealistic wildlife photography
- Scientifically credible
- One clearly identifiable adult animal
- Correct anatomy, proportions, eye structure, appendages, coloration, and markings
- Shown in an appropriate real-world environment
- Prominent enough to work as an edge-to-edge Encyclopedia header
- Fully visible without cutting off defining anatomy
- Naturally lit, with realistic optical depth and environmental texture
- Free from text, logos, borders, and watermarks
- Not an illustration, painting, plastic model, or 3D render
- Not a generic related species
- Not staged in an aquarium unless that is the biologically appropriate context for the species

Final photo requirements:

- JPEG, never PNG
- RGB with no alpha channel
- 4:3 landscape
- 1448x1086 pixels
- Progressive JPEG
- High visual quality, approximately quality 88
- Reasonably optimized file size
- Correctly named:
  `<creature-id>-photo.jpg`

Save it in:

`Sources/Encyclopedia/Resources/Assets.xcassets/<creature-id>-photo.imageset/`

Create the project-standard `Contents.json`.

7. Final validation

Before finishing:

- Visually inspect every generated asset.
- Confirm every configured growth stage has a sprite.
- Confirm the hero and Encyclopedia photo exist.
- Validate all `Contents.json` files.
- Confirm every sprite and hero has working transparency and transparent corners.
- Confirm sprites have exactly 3 pixels of alpha padding.
- Confirm the hero has suitable proportional padding.
- Confirm every sprite's long edge is between 1024 and 1280, and that the hero is exactly 512x512.
- Confirm each PNG is either color type 3 (palette, the normal result) or color type 6 (RGBA, meaning `pngquant` correctly declined it). Read this from the IHDR rather than trusting the tool's output.
- Confirm the Encyclopedia image is a progressive RGB JPEG at 1448x1086.
- Check for chroma-key halos, clipped anatomy, duplicate appendages, malformed eyes, and contradictory markings.
- Run `git diff --check`.
- Compile both affected asset catalogs with `xcrun actool` for iPhone and iPad, and report the resulting `Assets.car` size:

```
xcrun actool --output-format human-readable-text --notices --warnings \
  --target-device iphone --target-device ipad --minimum-deployment-target 26.0 \
  --platform iphoneos --compile <outdir> \
  Packages/CreatureArt/Sources/CreatureArt/Resources/Assets.xcassets
```

- Do not commit unless separately requested.

Not an asset, but the thing most often shipped broken alongside one: a new species also needs `Species.<id>.Name` in `Sources/SharedUI/Resources/Localizable.xcstrings`. Unlike a sprite it has no fallback, so a species missing it renders the literal key on screen. Check it exists.

Continue iterating until every validation passes. Do not report partial completion as finished.

In the final response:

- Show the final hero and photorealistic image.
- List every generated sprite path.
- Report dimensions, color type, and file sizes.
- Report the compiled `Assets.car` size before and after.
- State that the Encyclopedia cross-check passed.
- State that asset-catalog compilation passed.
- Summarize the generation prompts and whether the built-in image workflow or a fallback was used.
````

### 5.3.3 Colour-morph asset generation prompt

The prompt below generates the asset set for **one colour morph** (Features §3.7.1) - every lifecycle sprite, the hero, and the Encyclopedia photograph. It is the sibling of §5.3.2 and inherits that section's style rules, compression pass and validation shape; what follows records only where it deliberately departs. **Keep this section as the source of truth**, for the reason §5.3.2 gives about itself.

**Scope: one morph a run.** Goldfish and betta carry five growth stages, so seven assets per morph; the guppy is a livebearer with four, so six. **All fifteen shipped morphs already have drawn art and a photograph**, so a run on one of them is a redraw: its imagesets and their `Contents.json` exist, and each asset is a file written in place. A new morph creates its imagesets instead. `Species.encyclopediaPhotoImage(variant:)` deliberately does not fall back to the species photo, so a morph without a photograph heads its entry with its own terminal-stage sprite.

**The base image is the canonical sprite, and that inverts §5.3.2's whole shape.** The species prompt generates a photorealistic baseline and draws from it because *anatomy* is the open question. Here anatomy is settled by the canonical and the open question is *pigment*, so every stage is a **repaint** of `<species>-<stage>.png` rather than a fresh drawing, and the real-world reference is scoped to colour and pattern at that age. It is the relationship the old placeholder generator had to the art, done by hand instead of by hue rotation.

**So a morph matches its canonical's exact pixel dimensions, not §5.3.2's 1024-1280 range.** The free species' canonical sprites run roughly 1360-1580 px on the long edge - pre-measurement files, per the note in §5.3.2 - and a morph that obeyed the cap while its canonical did not would be a different-sized fish that could no longer be compared pixel for pixel. **Do not normalise this back to the species rule.** If the canonical set is ever renormalised, the morphs follow it.

**The `VariantRepository.swift` code comments are the drawing brief, and the prompt sends the generator there before the localized prose.** They are written to whoever draws the morph and carry directives that appear nowhere else: keep the butterfly's fin band opaque with a crisp boundary, keep the mustard gas fin border thin, keep the tuxedo's tail off red or half-black-red collapses into it, keep the japan-blue demarcation sharp or the fish is the canonical one again. Several of them say so in those words.

**Silhouette parity is checked with a number, because it is the one failure a morph can have that nothing else catches.** An alpha-mask IoU against the canonical at 0.99, with a deterministic fallback when a generative edit drifts: flatten the canonical over an opaque background so every pixel carries defined RGB, repaint that, then transplant the canonical's alpha, which makes parity exact by construction and cannot fringe. The check exists because **`resolvesEveryStage` asks whether an imageset resolves, never whether it is right** - which is how the guppy's first two placeholder sets shipped with their caudal half replaced by magenta scanline garbage. `bubble-eye` is the single exemption: its sacs *are* the variety, so they are meant to extend the silhouette, and it is checked by overlay instead.

**Two checks are aimed at pairs rather than at the morph alone.** The terminal sprite is read at ~120 px against the canonical - roughly what the widget and the complication draw, which is the constraint every morph in the roster was selected over better-known alternatives to survive - and then against its four siblings, because four pairs on this roster are close enough that each lives on one specific difference holding (`tuxedo`/`japan-blue`, `tuxedo`/`half-black-red`, `red-koi`/`half-black-red`, `cambodian`/`mustard-gas`).

Two things the species prompt has to worry about and this one does not: **all 105 morph strings already exist in all nine languages**, so there is no localization step; and both asset catalogs are `.process("Resources")` SPM resources, so a new photo imageset needs no Xcode or project-file work.

````markdown
Generate the complete colour-morph asset set for this project.

MORPH: [morph-id]

Workspace:
- /Users/rokas/Projects/RJLabs.iOS.Pixfin

Use the image-generation skill and complete the entire workflow without stopping after one stage. Do not ask me for the species, the growth stages, the filenames, or the asset dimensions when they can be discovered from the repository. Only ask if an unavoidable tool limitation blocks completion.

Goal:
- Generate every lifecycle sprite for this one morph.
- Generate its hero asset.
- Generate its photorealistic Encyclopedia asset.
- Do not commit unless I request it separately.

One morph per run. Do not process the species' other morphs.

1. Discover the morph configuration

Find the morph in the repository and determine:

- Its species, from the `CreatureVariant(id: "<morph-id>", speciesID: ...)` entry in `Sources/AppDependencies/VariantRepository.swift`.
- That species' complete ordered growth-stage list, from `Sources/AppDependencies/SpeciesRepository.swift`. Read it; do not assume. Goldfish and betta run hatchling, fry, juvenile, sub-adult, mature. Guppy is a livebearer and runs newborn, juvenile, sub-adult, mature.
- Its scientific name and the existing canonical art for the species.
- The exact `Contents.json` structure used by the neighbouring imagesets.

Asset locations:

- Stage sprites and hero:
  `Packages/CreatureArt/Sources/CreatureArt/Resources/Assets.xcassets/<species-id>/<species-id>-<morph-id>-<stage-id>.imageset/`
  `Packages/CreatureArt/Sources/CreatureArt/Resources/Assets.xcassets/<species-id>/<species-id>-<morph-id>-hero.imageset/`

- Photorealistic Encyclopedia image:
  `Sources/Encyclopedia/Resources/Assets.xcassets/<species-id>-<morph-id>-photo.imageset/`

The morph id is an infix, and the species id and stage id are used verbatim. `goldfish-shubunkin-mature`, `betta-butterfly-hero`, `guppy-tuxedo-newborn`.

What is already on disk:

- **For a shipped morph, every imageset already exists** - each stage sprite, the hero and the photograph, all drawn. Overwrite each file in place, keeping its filename and leaving its `Contents.json` untouched. **Treat the existing art as the previous drawing, not as the brief**: a redraw exists because something about it is wrong, so check it against the brief rather than copying it.
- **For a new morph, nothing exists yet.** Create each imageset and its `Contents.json`, following the neighbouring `<species-id>-<morph-id>-<stage-id>.imageset` and `<species-id>-<morph-id>-photo.imageset` folders.

Both asset catalogs are `.process("Resources")` SPM resources, so a new imageset is picked up automatically. There is no Xcode or project-file step.

The morph's localized strings already exist in all nine languages. Do not add any.

Preserve unrelated user changes.

2. Read the morph's brief before generating anything

Two sources, and both matter.

**The code comment above the morph's `CreatureVariant` entry in `VariantRepository.swift`.** This is written to whoever draws the morph and carries directives that appear nowhere else: which features are the variety and which are forbidden, what fails at thumbnail size, and which sibling morph it must not be confused with. Read it as a drawing brief, because that is what it is. Examples of the kind of instruction it holds: keep the butterfly's fin band opaque with a crisp boundary, keep the mustard gas fin border thin, leave the tuxedo's caudal fin alone, keep the japan-blue demarcation sharp.

**The `Morph.<morph-id>.*` English strings in `Sources/SharedUI/Resources/Localizable.xcstrings`.** Seven keys: `Name`, `Origin`, `Blurb`, `Description`, `Fact1`, `Fact2`, `Fact3`. `Blurb` is the one-line statement of what it looks like. `Description` is two paragraphs and usually says how the colouring is produced and how it develops with age. The facts often carry a developmental detail that decides the stage ramp.

Build an internal checklist from both: which fields of colour sit where, how sharp each boundary is, which fins are affected, and at what age each element arrives.

**The brief is the source of truth.** If a generated sprite contradicts it, fix the sprite. Do not rewrite the brief to accommodate an incorrect generated image unless I explicitly request a content change.

3. The morph contract

A morph is one real, named cultivated variety of the species. Three rules govern every sprite, and they are not stylistic preferences.

**Pigment and pattern only.** A morph shares its species' body, fins, pose and on-screen size exactly. Only its colouring differs. The app reads the creature's growth stage from its *form* at a constant size, so a silhouette that changed with the morph would corrupt the one signal the sprite carries. This rules out finnage, body shape and eye structure even when the real-world variety is defined by them. A Black Moor is a telescope-eyed, egg-bodied, double-tailed fish and the sprite draws none of that: it draws the black, on the shipped single-tail body.

**One deliberate exception: `bubble-eye`.** Its variety is two fluid-filled sacs under the eyes and nothing else - bubble eyes are bred in every colour there is, so there is no colouring that identifies one. It ships on an explicit product call rather than on the rule above. Draw the sacs. Decide how much of the silhouette they carry, knowing that the further that goes the more of the growth-stage signal it spends, and change nothing else about the fish.

**The morph develops across the stages.** Near-indistinguishable from the canonical at the first stage, unmistakable at the terminal one. This is biologically true - a goldfish hatches bronze and turns, a tuxedo guppy carries little more than a smudge when young, a betta hatches with almost no finnage for a fin band to sit on - and it makes the purchase a slow reveal rather than an instant swap. Read the morph's own `Description` and facts for how its particular variety arrives; several state it outright.

The corollary is that the first-stage sprite is very nearly the canonical first-stage sprite. That is correct, not a failure.

**Legibility at small size is a hard constraint, not a nicety.** The widget and the watch complication draw a creature at roughly 40 pt. Every morph in this catalog was chosen over better-known alternatives because it survives that. Prefer large fields of flat colour and crisp boundaries; fine barring, soft gradients and low-contrast detail turn to mush.

4. Generate every lifecycle sprite

Process every growth stage in order. Do not stop after the first successful stage.

For each stage:

A. Establish what the variety actually looks like at that age

Generate or reason from a scientifically credible photographic reference of that named variety at that developmental stage. The anatomy is already settled by the canonical sprite, so this reference is about **colour and pattern only**: which pigment is present, where the boundaries fall, how far the pattern has developed at that age.

Where the variety's development at a given age is undocumented, follow the `Description` and the facts, and interpolate the ramp smoothly between the canonical-looking first stage and the fully expressed terminal one.

B. Repaint the canonical sprite

The base image is the canonical stage sprite:
`Packages/CreatureArt/Sources/CreatureArt/Resources/Assets.xcassets/<species-id>/<species-id>-<stage-id>.png`

Repaint it. Do not redraw it. The instruction to the model is a recolour: keep the outline, the pose, the fin shapes, the eye position and the framing exactly as they are, and change only the colours and markings on the body and fins.

Style, inherited unchanged from the canonical set:

- Smooth vector-gradient cartoon on a fully transparent background.
- No outline or contour stroke. Form is defined by the silhouette, the internal colour shapes and smooth shading.
- Shade through hue rotation rather than neutral darkening: shadows move toward the deeper, more saturated end of the colour, highlights toward a pale warm desaturated tint. Avoid muddy grey or brown shading. Genuine dark markings are allowed where the variety has them.
- One soft light source from above and slightly in front, matching the canonical.
- Scales, rays and skin structure stay as restrained low-contrast tonal detail following the body's curvature.
- The eye keeps its canonical size, shape and position. A morph may change iris or eye colour where the variety genuinely does - an albino's eyes are red - and may change nothing else about it.

Do not draw an outline, a cast shadow, water, scenery, props, photorealistic texture, a 3D-rendered look, a mascot expression, enlarged eyes, or any text, logo, border or watermark.

If the variety involves metallic, nacreous or iridescent scales, render that as a deeper and more layered version of the colour rather than as specular highlights or a chrome effect - it must still read as flat cartoon shading.

C. Prepare the sprite for the catalog

Each final sprite must be:

- PNG, real transparency, straight (non-premultiplied) alpha.
- **Exactly the same pixel dimensions as the canonical sprite it was painted from.** Not the 1024-1280 range in the species prompt: a morph has to be silhouette-identical to its canonical, and matching dimensions is what makes that checkable pixel for pixel. The canonical free-species sprites run roughly 1360-1580 px on the long edge, from before that range was measured. If the canonical set is ever renormalised, the morphs follow it.
- Free from chroma-key halos and coloured edge fringes.
- Compressed with the same two-step pass the shipped catalog uses:

```
pngquant --quality 85-100 --skip-if-larger --force --ext .png <file>
oxipng -o max --strip safe <file>
```

Both are Homebrew formulae (`brew install pngquant oxipng`). `pngquant` is the step that matters: Xcode decodes and re-encodes every image, so a lossless-only pass leaves the compiled `Assets.car` byte-identical. `--skip-if-larger` will decline a gradient-heavy sprite it cannot palettize at the quality floor; that is correct, leave it RGBA and do not lower the floor to force it.

- Named `<species-id>-<morph-id>-<stage-id>.png`, written over the existing file (or into a new imageset for a new morph).

D. Verify silhouette parity

Run this on every stage before moving on:

```
python3 - <<'PY'
from PIL import Image, ImageChops
canon = "Packages/CreatureArt/Sources/CreatureArt/Resources/Assets.xcassets/<species>/<species>-<stage>.imageset/<species>-<stage>.png"
morph = "Packages/CreatureArt/Sources/CreatureArt/Resources/Assets.xcassets/<species>/<species>-<morph>-<stage>.imageset/<species>-<morph>-<stage>.png"
c = Image.open(canon).convert("RGBA"); m = Image.open(morph).convert("RGBA")
assert c.size == m.size, f"size mismatch {c.size} vs {m.size}"
b = lambda im: im.getchannel("A").point(lambda v: 255 if v >= 128 else 0)
a1, a2 = b(c), b(m)
i = ImageChops.darker(a1, a2).histogram()[255]
u = ImageChops.lighter(a1, a2).histogram()[255]
print(f"IoU {i/u:.4f}")
PY
```

- **0.99 or above passes.**
- **Below 0.99 means the model redrew the fish rather than repainting it.** Do not nudge it. Use the deterministic route instead: flatten the canonical over an opaque background so every pixel carries defined RGB, repaint that, then transplant the canonical's alpha channel onto the result (`out.putalpha(canon.getchannel("A"))`). That makes parity exact by construction and cannot fringe, because the RGB is defined everywhere the new alpha is opaque.

**`bubble-eye` is exempt**, since its sacs are meant to extend the silhouette. Check it by overlaying against the canonical by eye instead: the body, fins, pose and overall size must be unchanged, and the sacs must be the only addition.

5. Check the ramp and the small-size read

With every stage sprite in place:

- View them together in stage order. The morph must arrive gradually and plausibly, in the way this particular variety actually arrives. Nothing should switch on between two stages.
- Confirm the first stage is very nearly the canonical first stage, and that the terminal stage is unmistakable.
- Confirm nothing in the silhouette changed anywhere along the ladder.
- Downscale the terminal sprite to about 120 px on the long edge - roughly what the widget and the complication draw - and put it beside the canonical terminal sprite at the same size. The two must still be plainly different fish. If they are not, the morph has failed the constraint it was selected for.
- Put it beside the species' other morph sprites at that same small size. Each of a species' five morphs must be distinguishable from all four of its siblings, not merely from the canonical. Several pairs in this catalog are close enough that each relies on one specific difference holding - check the brief for which.

If anything contradicts the brief or breaks the ramp, regenerate or edit the sprite.

6. Generate the hero asset

Inspect the species' canonical hero:
`Packages/CreatureArt/Sources/CreatureArt/Resources/Assets.xcassets/<species-id>/<species-id>-hero.imageset/<species-id>-hero.png`

The hero is dramatically simpler than the lifecycle sprites - broad smooth shapes, a very small palette, mostly flat fills, no micro-texture, no fine markings, strong silhouette at thumbnail size. It is drawn to read in a 56 pt circle on the tank's morph button and in a 36 pt disc on a roster row, so it is the one asset whose entire job is to be recognised as a colour at very small size.

Repaint the canonical hero the same way the stage sprites were repainted, applying the morph at **full strength** - the hero carries no stage and is always the fully expressed variety. Keep the pose, the silhouette, the padding and the simplification exactly. Retain only the variety's large defining fields of colour; do not add detail the canonical hero does not have.

Final hero requirements:

- Transparent PNG, 512 x 512, matching the canonical hero exactly.
- Same compression pass as section 4C.
- Silhouette parity checked the same way as section 4D.
- Named `<species-id>-<morph-id>-hero.png`, written over the existing file (or into a new imageset for a new morph).

7. Generate the photorealistic Encyclopedia asset

Generate one real-world photograph of **this named variety** - not the species. A Shubunkin goldfish, a Marble betta, a Half Black Red guppy. Getting the variety right is the whole point of the asset: the app deliberately refuses to fall back to the species photograph here, because a picture of a different variety contradicts the page it heads.

The image must be:

- Genuinely photorealistic photography, scientifically credible, one clearly identifiable adult animal.
- Correct for the variety: the right pattern, the right colour fields, the right boundaries, and the finnage and body shape the real variety has (unlike the sprite, the photograph is under no silhouette constraint - a photographed Black Moor really does have telescope eyes and a double tail).
- Shown in an appropriate context. These are cultivated ornamental varieties, so a planted aquarium, a show tank or a clean studio tank is the right setting - this is a deliberate departure from the wild-habitat rule that governs species photographs.
- Prominent enough to work as an edge-to-edge header, fully visible, without cutting off defining anatomy.
- Naturally lit, with realistic optical depth and texture.
- Free from text, logos, borders and watermarks. Not an illustration, painting, plastic model or 3D render.

Final photo requirements:

- JPEG, never PNG. RGB with no alpha channel.
- 4:3 landscape, 1448 x 1086 pixels, progressive, approximately quality 88.
- Named `<species-id>-<morph-id>-photo.jpg`.

Save it in `Sources/Encyclopedia/Resources/Assets.xcassets/<species-id>-<morph-id>-photo.imageset/`, over the existing file, or with a project-standard `Contents.json` for a new morph.

8. Final validation

Before finishing:

- Visually inspect every generated asset.
- Confirm every growth stage has a sprite, plus the hero and the photo.
- Confirm every asset was written in place with its `Contents.json` unchanged, or, for a new morph, that every new imageset's `Contents.json` matches its neighbours.
- Confirm every sprite and the hero have working transparency and transparent corners.
- Confirm every sprite matches its canonical's exact dimensions, and that the hero is 512 x 512.
- Confirm the silhouette parity check passes for every stage and the hero (`bubble-eye` excepted, checked by overlay).
- Confirm each PNG is either colour type 3 (palette, the normal result) or colour type 6 (RGBA, meaning `pngquant` correctly declined it). Read this from the IHDR rather than trusting the tool's output.
- Confirm the Encyclopedia image is a progressive RGB JPEG at 1448 x 1086.
- Check for chroma-key halos, clipped anatomy, malformed eyes and markings that contradict the brief.
- Run `git diff --check`.
- Compile both affected asset catalogs with `xcrun actool` for iPhone and iPad and report the resulting `Assets.car` size:

```
xcrun actool --output-format human-readable-text --notices --warnings \
  --target-device iphone --target-device ipad --minimum-deployment-target 26.0 \
  --platform iphoneos --compile <outdir> \
  Packages/CreatureArt/Sources/CreatureArt/Resources/Assets.xcassets
```

- Do not commit unless separately requested.

Continue iterating until every validation passes. Do not report partial completion as finished.

In the final response:

- Show the hero, the terminal-stage sprite and the photorealistic image.
- Show the full stage ladder in order.
- List every written asset path.
- Report dimensions, colour type and file sizes.
- Report the silhouette-parity IoU per stage.
- State that the brief cross-check passed and that the small-size read against the canonical and the sibling morphs passed.
- State that asset-catalog compilation passed.
- Summarize the generation prompts used and whether the built-in image workflow or a fallback was used.
````

### 5.4 If we outgrow file-based storage

For collections that get genuinely large (hundreds of completed tanks), the upgrade path is [`sharing-grdb`](https://github.com/pointfreeco/sharing-grdb) - Point-Free's SQLite-backed integration with `swift-sharing`. Same `@Shared` API, SQLite under the hood. **Not in v1.** Pixfin's data volumes don't justify it yet - per §5.3's metadata-only rule, even 30 years of paid-user tanks is < 5 MB, deep inside file-storage's comfort zone.

---

## 6. HealthKit integration pattern

```
iOS background delivery
    ↓
HealthKitClient.observerQuery (live in dependency)
    ↓
Effect.send(.healthDataDidUpdate(samples))
    ↓
HealthSyncFeature reducer
    ↓
Updates @Shared(.fileStorage) currentTank
    ↓
Widget timeline reload + push notification if milestone hit
```

**Permission strategy:** sequenced over onboarding, not bulk-requested. Each permission has its own value-justifying screen.

**Access is re-probed on every return to the foreground**, not only at launch (`HealthSyncFeature.refreshAccess`, off `AppFeature`'s scene-phase signal). HealthKit has no callback for a permission the user changes in the Health app, and the only way there is out of the app and straight back - so the return is where the answer is re-read, and the observer arms on whichever probe first finds steps readable. The one other place it can change under a running process is the onboarding replay in Settings, which asks in-app, so its close runs the same re-read (Features §3.3). Features §3.3 has the surfaces this feeds. A return is any activation after the scene has been in the background, which includes the first open of a process launched in the background; a normal launch's inactive → active hop and a Control Center pull-down are not.

**A probe on a locked device answers nothing, and is treated as no answer.** HealthKit's store is encrypted while the device is locked, and a read made then fails with `errorDatabaseInaccessible` whatever the permission is, so `HealthKitService.stepsReadAccess()` is three-valued (`.readable` / `.notReadable` / `.unknown`), with `.unknown` reserved for that one error. On `.unknown` HealthSync changes no state, emits no delegate and no analytics, and arms no observer; it waits on `ProtectedDataService` for the device's next unlock and asks again, and any real answer - from that wait or from the activation re-probe - cancels the wait. Features §3.3 has the reasoning and the production numbers, and how Settings and the Progress tab handle the same answer.

**Background delivery:** uses `HKObserverQuery` + `enableBackgroundDelivery`. The observer fires an `Effect` that updates the shared step count; `HealthSyncFeature` emits `.delegate(.stepsUpdated)`, which the parent (`AppFeature`) forwards into `TankFeature.progression(.stepsChanged)` — so a step delivery that lands the final bar completes the tank and fans the new state to the widget (via `WatchSyncFeature`, §7). The observer is armed at process launch (Conventions §9), and it calls HealthKit's completion handler *after* the step read, so a background-delivery relaunch of a terminated app has a window to process the delivery before iOS suspends it — best-effort, device-only-testable. **That best-effort window is why the tank-completion push was removed** (Features §3.6): a notification promised on a chain this conditional is one the app cannot keep.

---

## 7. Widget pipeline

The home-screen widget is the **`Widgets` package target** (`TankWidget` + `TankWidgetProvider` + `TankWidgetView`), mounted by the thin `Widget/` Xcode extension's `@main WidgetBundle`. It does **not** run the live SpriteKit scene or the `TankFeature` reducer — it renders a static snapshot, deriving bars / stage / day from `ProgressionBudgets` exactly as the home tab and watch complication do, so the surfaces can't drift.

**Seven families:** system small / medium / large, the **iPad-only extra-large**, plus the three lock-screen accessory families (circular / rectangular / inline), all from one `Widget` switching on `widgetFamily`. The extra-large canvas is roughly 2:1 (752×364 on a 13" iPad) - twice `large`'s width at about its height - so it takes the **medium** family's side-by-side shape at larger type, rather than a stretched `large`.

**The declared family list lives on `TankWidget.supportedFamilies`, not inline in the configuration, and that indirection is the fix for a real defect rather than tidiness.** Nothing in the compiler ties a family's *layout* to its *declaration*: `TankWidgetView` handled `systemExtraLarge` in its background switch from early on, and because the configuration never listed it, the largest tile simply rendered dimmed in iPadOS's resize picker with no error anywhere. `TankWidgetSnapshotTests` now asserts its own family matrix equals that list, which fails in both directions - a declared family with no baseline, and a family given a layout but never offered.

**Data — a cached snapshot file, not `@Shared` directly.** The widget is a separate process. Rather than re-read and re-derive the gameplay `@Shared` slices, the app writes the **same fully-computed `WatchTankSnapshot` it pushes to the watch** to an App Group file (`widget-snapshot.json`), and the widget just renders it — one projection feeds both glance surfaces, so they can't drift, and the widget never duplicates the progression math. An App Group file is cross-process in DEBUG and Release alike:

```
WatchSyncFeature  (app — on every @Shared change, §2.5's `distribute`)
    ↓  WatchTankSnapshot.make(...)
    ↓  WidgetSnapshotStore.save(...)  +  WidgetCenter.reloadAllTimelines()
App Group file (widget-snapshot.json)
    ↓
TankWidgetProvider.getTimeline  (widget process)
    ↓  re-projects the snapshot onto each entry's date (now + next local midnight): the day counter and today's walk
TankWidgetView  → creature sprite (bundled SharedUI atlas, §5.3.1) + the tank's bar and today's walk over the tank's own water
```

`WidgetSnapshotStore` (`AppDependencies`) is the iOS-widget analogue of `WatchSnapshotStore` (§2.5). Widget renders are static images, not live SpriteKit — same art, different render path.

**The water is the tank's own, drawn as a still and always dark.** `GlanceWaterBackdrop` (SharedUI, shared with the watch glance) draws the tank's journey at the keyframe the tank itself is drawing (the whole scenery segments its bar has crossed), through the share cards' still pieces (§3.1.2): WidgetKit renders a view once, as `ImageRenderer` does, so the live SpriteKit field would arrive empty. A finished tank takes the journey's last keyframe (`WatchTankSnapshot.glanceWater`, in `Progression`), and the tile with no tank draws Still Water. It all sits inside `.containerBackground`, so iOS still removes it on the Clear and Tinted home screens and in StandBy.

- **Pinned to the journey's dark palette, because every label is white.** White clears the dark stops at 4.89:1 at worst (Freshwater's) and fails the Light stops of 14 of the 17 journeys, down to 1.13:1. So a Light-mode home screen shows the Dark-mode version of the tank's water, as it showed the dark theme gradient before.
- **The words get room over the water.** A 0.25 black wash dims the whole tile, and where a family draws its labels the particles thin to 0.15, which keeps white at 4.87:1 even where the brightest particle in the catalog, a `freshwater-drift` bubble, crosses a glyph. The wash covers the whole tile because, confined to the words, it left the creature's side visibly lighter than the column beside it, a panel over the water rather than water. The light rays stay whole, since a shaft that fades partway down reads as a fault. `GlanceWaterBackdropTests` holds both floors.
- **The particles are born in the open water, not under the words.** The tile carries the particles its whole area would, spread evenly around the creature and through their lives, and never fewer than four lit enough to see (`StaticParticleField`'s `spawnRegions` and `minimumCount`, which the share cards leave at their defaults). The floor counts marks rather than particles because a bubble is lit a quarter of its life: four bubbles showed about one. Scattered over the whole tile, a small tile's handful could all land under the words, where the thinning hides them, and on a Day 1 `quiet-pond` tank every duckweed did, leaving the water around the creature empty.
- **The watch glance draws the same water** (Features §3.4), full-bleed under the time. Its words have no fixed place on seven display sizes, so it measures its rows (an anchor preference) where the widget writes its families' zones out, and the strip the time sits in counts as one. Its ring is open water, it asks for six lit particles where the tile asks for four, and there is no water while the wrist is lowered. **Its dark palette is in the colour sets**: watchOS has no appearances, so the watch's catalog keeps each stop's Any variant and drops the Dark one, and the first watch build drew the Light stops under white type. Each stop a glance draws carries a `watch` entry with its Dark values, which iOS never compiles; `GlanceWaterBackdropTests` holds the two equal.

**Midnight needs no reload:** each entry is the stored snapshot put through `WatchTankSnapshot.make` again for its own date, so the midnight entry turns the day counter over and starts today's walk from no steps against the last goal read, which is all a widget that cannot read Health knows until the app next writes.

**The creature sprite arrives the same way, and for the same reason the watch's does (§2.5): the extension does not link the art catalog.** Xcode copies an SPM resource bundle into every product that links its target, so a widget able to resolve sprites itself would carry a second ~93MB copy of the catalog inside the app. `WatchSyncFeature` writes the current species-and-stage sprite to `CreatureSpriteCache` — the same App Group container the snapshot goes to — downscaled to a 1100px long edge (`CreatureSpriteTransfer.widgetMaxDimension`, larger than the watch's 400px because the binding family is `systemLarge` on the largest **iPhone** — its sprite takes the widget's full width at scale 3, needing ~966px, where the iPad's wider `systemExtraLarge` only needs ~692px at scale 2), and `TankWidgetView` reads it back. **This adds no new failure mode**: a widget that cannot see this write cannot see its snapshot either, and would be rendering stale state regardless. The write is gated on the key actually changing, and only then is a second `reloadAllTimelines()` requested — the numbers change on nearly every distribution while the creature's appearance changes only on a stage advance.

`TankWidgetView.sprite` therefore falls through **cache → catalog → SF Symbol**, exactly like the watch glance. The catalog branch is never taken in the extension and is not dead code: `TankWidgetShowcase` mounts the same view *inside the app*, for onboarding's placement page, the widgets at the top of Settings, the widget how-to's pictures (§3.17) and the App Store deck's 06_Glance, and the app does ship the catalog.

**Tap-through + adoption analytics.** Each family carries a `.widgetURL` (`pixfin://widget?family=…`, built by `WidgetDeepLink`; the `pixfin` scheme is registered in `App/Info.plist`). The app handles the tap via `RootView.onOpenURL` → `RootFeature` → `AppFeature`, which surfaces the Tank tab and records `widget_opened` with the family plus the shared creature context (Stack §11). Separately, `AppFeature` queries `WidgetInfoService` (`WidgetCenter.getCurrentConfigurations`, §2.4) once per process, at the scene's first activation, and records `widget_active { widget_count, widget_families }` when ≥1 widget is placed. **Not at launch, which is where it used to be asked**: the launch cascade also runs for a background relaunch nobody opens, and 238 of a fortnight's 299 `widget_active` came from exactly those launches (§11).

---

## 8. Monetization (subscriptions only)

| | |
|---|---|
| Framework | StoreKit 2 |
| Wrapper | `StoreKitClient` TCA dependency |
| Products | `pixfin.subscription.yearly` (auto-renewing, $44.99), `pixfin.subscription.monthly` (auto-renewing, $9.99), and `pixfin.subscription.yearly.discount` (auto-renewing, $22.99, 3 days free), sold only on the special offer (Features §3.16). `pixfin.lifetime` (non-consumable) is off sale but still restored. *(A fourth, `pixfin.morph`, was the $0.99 colour-morph consumable; retired - see below.)* |
| Free trial | 7-day intro offer on the yearly subscription |
| Receipt validation | On-device (StoreKit 2) — no server |
| Purchase presentation | `Product.purchase(confirmIn:)` with the active `UIWindowScene`, never the scene-less `purchase()`. `SubscriptionService` goes through `Product.purchaseConfirmingInActiveScene()`; see *Presenting the payment sheet* below for why. |
| Revenue analytics | `paywall_purchase_succeeded` carries `revenue` + `currency` from `SubscriptionProductInfo`, so ARPU / LTV are analysable in PostHog rather than inferred from plan counts. StoreKit supplies the numeric `price` and ISO `currencyCode` alongside the formatted `displayPrice`; the number is never parsed back out of the formatted string, which would mean undoing a locale-aware format and mis-reading `"34,99 €"`. The pair is **omitted when the price fetch failed** (purchase re-reads the product independently, so it can genuinely succeed without them) — an absent property beats a `0` that would drag every average down. |
| Failure reporting | Restore / purchase failures record `error_code` — a stable, closed set from `SubscriptionError.analyticsCode`, with anything foreign collapsing to `unknown`. **Never `localizedDescription`:** StoreKit and Foundation localize theirs, so a single failure would arrive as one string per shipped language and never aggregate, and the set is unbounded besides. A cancellation is **two** codes rather than one - see *A cancel is two different things* below. |
| Restore purchases | On the paywall and the onboarding tour's first page; Settings carries none (Features §3.17) |
| Offer codes | Redeemed through Apple's sheet from the paywall (Features §3.16), in the App Store, or through a redemption link; recorded as `offer_code_redeemed` by the one transaction listener (below) |

**Two products on sale** (per Features §4): two auto-renewing subscriptions. The non-consumable Lifetime tier ($79.99) is off sale since 3.0.0 but never deleted: it never expires, its buyers' entitlement state is `.lifetime` (no `renewsOn` date), and the products fetch still asks for it, though no page draws it. *(There was a fourth - the $0.99 colour-morph consumable - retired when the morph became free; see below.)*

**Presenting the payment sheet: pass the scene, never let StoreKit guess.** The context-less `Product.purchase()` has to work out a presentation context for itself, and when it cannot it reports `StoreKitError.userCancelled` - which from the app's side is indistinguishable from the buyer tapping Cancel. That is what shipped, and it is what the funnel had been recording: measured on 2026-09-20 over every purchase attempt on record, **19 of the 21 attempts from App Store builds returned "cancelled" 51 to 685 ms after the tap**, less time than the sheet takes to animate in, the fastest being 51 ms; the identical code against sandbox took 3 to 14 s and produced the only completed purchase in the app's history. Second attempts in a session came back faster than first ones (291 -> 51 ms, 559 -> 95 ms, 685 -> 134 ms), which is a cached local refusal rather than a person. Both paywalls are themselves modal sheets, so the sheet StoreKit has to present goes **over one that is already up** - the case a guessed context is least likely to get right. `Product.purchaseConfirmingInActiveScene()` (`AppDependencies`) resolves the scene and is the only purchase entry point; three things about it are load-bearing:

- **`foregroundInactive` counts as presentable, not just `foregroundActive`.** A scene mid-presentation of another modal reads as inactive, which is exactly what a paywall sheet does to it - excluding it would reproduce the bug. Backgrounded scenes are skipped, because they cannot present at all, so the resolver returns nil rather than handing StoreKit a scene guaranteed to fail.
- **The whole purchase is `@MainActor`, rather than a scene accessor the services hold.** `UIWindowScene` is not `Sendable`, so it can never leave the main actor; both `purchase` overloads are main-actor anyway.
- **`#if os(iOS)`, never `#if canImport(UIKit)`.** watchOS imports UIKit and has neither `UIApplication`, `UIWindowScene`, nor this overload - the identical trap §2.4 records for `HealthKitService` and §3.1.1 for `ParticleEmitterFactory`.

What it does **not** rule out is a purchase refused account-side (Screen Time -> Content & Privacy -> In-App Purchases set to Don't Allow refuses instantly too). That would not plausibly account for 100% of attempts including every Apple review pass, but the split below is what will say so either way.

**A cancel is two different things, and collapsing them hid the defect above for three weeks.** `SubscriptionError` carries both:

| Case | Source | Means | Reports |
| ------------------- | ----------------------------------- | ---------------------------------------- | ------------------------------------------------------------------- |
| `.cancelled`        | `PurchaseResult.userCancelled`      | the buyer saw a sheet and said no        | `paywall_purchase_cancelled`                                       |
| `.storeKitCancelled`| thrown `StoreKitError.userCancelled`| StoreKit refused the request             | `paywall_purchase_failed`, `error_code: storekit_cancelled`        |

`storeKitCancelled` is deliberately **not** treated as a cancellation anywhere downstream, and the paywall's three existing predicates already give it that for free: it takes the generic failure message rather than *"Purchase canceled"* (which would be a lie - nothing was cancelled), it carries an `error_code`, and it never earns the transaction-abandonment offer, because there is no price the buyer declined (Features §3.16). Before the split it took the cancel branch on all three, which is how a defect affecting every App Store purchase attempt read as ordinary funnel drop-off.

**Restore keeps the single `.cancelled`, and that asymmetry is deliberate.** `AppStore.sync()` has no result type, so a thrown `userCancelled` is the only signal it ever gives for the buyer dismissing the App Store sign-in sheet. There is nothing there to split it against, so splitting it would only lose the meaning. (Its instant `error_code: cancelled` events on review devices may well be the same underlying refusal; the purchase path is where that is now answerable.)

**How to read the result.** The next release settles the root cause without further instrumentation: if `error_code: storekit_cancelled` is what arrives, the sheet is still not opening; if `paywall_purchase_cancelled` returns carrying honest multi-second latencies, the presentation fix worked and those are real buyers declining. **Never read a cancel's count without its latency** - that is the single measurement that separated the two, and it is available on any two adjacent events via `dateDiff('millisecond', ...)`.

**The colour-morph consumable (`pixfin.morph`) is retired, and `MorphPurchaseService` with it.** The morph was $0.99 for a free user and free with a subscription; the hard paywall removed the tier that distinction described, so it is free to anyone who can open the app (Features §4). **No Buy tap was ever recorded in production**, so there are no outstanding transactions in the wild and the removal needed no migration. Four things went: the product and its price fetch, the `PendingMorph` credit that bridged paying at the naming step and the tank being written on confirm, the `Transaction.unfinished` reconcile that honoured an Ask-to-Buy approval or a replay after a reinstall, and `Tank.purchasedMorphs` / `GalleryRecord.purchasedMorphs`, the per-tank record of which varieties had been paid for. `MorphOffer` no longer links `AppDependencies` at all.

**One rule outlives it, and the guard it names is still in the code: a service must not finish transactions it does not own.** `SubscriptionServiceImpl`'s `Transaction.updates` loop used to call `finish()` unconditionally on every verified transaction, which meant a morph consumable arriving there - an Ask-to-Buy approval, or one replayed unfinished from a previous launch - was finished having granted nothing: a paid purchase, silently dropped. It guards on the product being one of its own, stated as ownership rather than as a morph branch, so that file carried no dependency on the morph domain and needed no edit when that domain went. **Keep the guard.** It is what would stop a future non-subscription product being swallowed the same way, and **there is still exactly one `Transaction.updates` iterator in the app** - a second would race it over the same transaction, and whichever won would decide whether the user got what they paid for.

**Offer codes are reported by the transaction listener, and only there.** A code can be redeemed in Apple's sheet inside the app, in the App Store, or through a redemption link, and all three arrive the same way: as a transaction on `Transaction.updates`. So `SubscriptionServiceImpl`'s loop, the app's one iterator, recognises a redemption (`OfferCodeRedemption(transaction:)`) and hands it to a buffered stream that `AppFeature` consumes from launch, which records `offer_code_redeemed { plan, offer_id }`. It is the only event that sees the App Store and link redemptions at all, and the canonical count of redemptions wherever they happened.

- **`offer_id` names the offer, never the code.** It is `Transaction.Offer.id`, which StoreKit fills with the offer's reference name for a code offer; the code that was typed is not exposed. Every code created under one offer therefore reports as one, and numbers per creator need an offer per creator - which the cap of 10 active offers per product bounds.
- **Three rules keep the count honest.** A **renewal** inside a pay-as-you-go code carries the same code offer, so only the purchase counts. A **revoked** transaction is StoreKit delivering the same one again with a revocation date, not a second redemption. And **the morph is not reported at all**: its transaction stays unfinished until a tank spends it, and StoreKit replays unfinished transactions on every launch, so it would count once per launch. A plan's transaction is finished the moment the listener handles it and is delivered exactly once.
- **The stream is buffered for the reason the push-tap stream is.** A code redeemed while the app was closed reaches the listener at the next launch, which on a fresh install is during onboarding, before `AppFeature` exists to subscribe. The same fact puts the event on the background allowlist (§11): that next launch can be a background relaunch, and the listener finishes the transaction there, so a dropped event is a redemption lost for good.

**No advertising.** Pixfin is permanently ad-free for free and paid users alike (per Features §4 and §5 principle 6). This means:

- **No AdMob, no ad-network SDK, no IDFA access.** Removes the entire `ASIdentifierManager` surface.
- **No ATT prompt.** Apple requires ATT only when an app accesses IDFA or shares user/device data with third parties for advertising — Pixfin does neither.
- **No UMP / Google consent SDK.** UMP exists to serve ad-network consent flows; without ads we don't need it.
- **No `AdsClient` dependency.** Removed from §2.4.
- **App Store Privacy Nutrition Label declares "Data Not Used to Track You"** — strongest possible privacy posture.
- **One less Settings entry.** No "Tracking & Ads" row needed (per Features §3.17).

**Consequences for the IAP funnel:** the "remove ads" lever doesn't exist, so subscription pitches lean on premium themes, all-encyclopedias access, expanded paid-tier species roster (25 creatures across four premium themes vs free's 3 fish), unlimited gallery, and the **Progress tab** (the plan, goals met, activity calendar, personal bests, tank records - per Features §3.19), behind the one paywall like everything else (per Features §4 "What subscription unlocks"). The advanced-stats layer was originally a deferred v2 `InsightsView`, shipped in v1.0 as per-card-gated Stats cards, and became that tab in 3.0.0. The original personality-archetype system remains a deferred v2 lever (§6.9). The paid levers together carry the v1 value proposition.

---

## 9. Push notifications

- **Local only.** No server, no push certificates, no backend.
- `NotificationsService` schedules the user's own walk reminders and the one trial reminder (Features §3.6). It used to expose a `scheduleMilestone` one-shot for tank completion; that went with the push. **The trial reminder has a prefix of its own, `pixfin.trial-reminder.`, never listed among the walk reminders'**: every walk-reminder re-schedule clears those, and launch, the tank and the reminders sheet all re-schedule, so a trial reminder under one would be gone days before it was due. Launch takes it down only when StoreKit says the free week will not renew (`TrialReminder.withdrawIfObsolete`), and asks only when one is queued. **Every re-schedule cancels by identifier prefix** - the current `pixfin.walk-reminder.` and every prefix the app has used before (`legacyReminderIdentifierPrefixes`, today the water reminders' `pixfin.water-reminder.`) - so a repeating request an older build queued is removed rather than left firing beside its replacement. **The walk reminders themselves are dated one-shots now**, a request per reminder per day under `pixfin.walk-reminder.<id>.<y-m-d>`, each with its own words and an image attachment written to a file of its own, since the system moves an attachment's file into its store (Features §3.15). A calendar-triggered repeating notification never expires on its own, so dropping a prefix from that list is how a retired reminder would come back to life on devices that never re-scheduled.
- All notifications user-toggleable per category (`milestones`, `dailyReminders`, `streakAlerts`).
- Reducer schedules → `UNUserNotificationCenter` → fires when triggered.
- **Nothing is scheduled on tank completion.** The completion push is gone (Features §3.6), so the live path and the launch reconcile now archive identically and the payoff is entirely in-scene.
- **Foreground presentation is opt-in — `NotificationPresenter` (`AppDependencies`).** Without a `UNUserNotificationCenterDelegate` iOS silently drops anything that comes due while the app is active, so a reminder due at 14:00 simply never appeared if Pixfin happened to be open. The delegate is installed from `AppLaunch.bootstrap()` and returns `[.banner, .sound, .list]`. It is not `@MainActor` — the delegate's `@objc` requirements are nonisolated, so a main-actor class can't witness them. This doesn't affect the completion push, which is gated at *schedule* time and so is never queued while the app is active.
- **Taps are reported too, through the same delegate - this is what closes the re-engagement loop.** Without a `didReceive` callback iOS tells the app nothing about a tap at all. `NotificationPresenter` implements it and yields a `PushNotificationKind` (`walk_reminder` / `trial_reminder` / `water_reminder` / `other`, classified from the request-identifier prefix its scheduler stamped on it - the `milestone` case went with the completion push, Features §3.6; `water_reminder` is only ever a reminder an older build queued and nothing schedules any more, kept so a tap on one after the update is counted as what it was) into an `AsyncStream`, which `AppFeature` consumes at launch alongside the HealthKit observer; a walk reminder's tap surfaces the Home tab, a trial reminder's Settings, where the subscription is managed, and either records `push_opened { push_kind }`. **The stream is created and buffered at type-load, not when the consumer attaches** - tapping a notification is frequently what *launches* the app, so iOS delivers the tap during startup, before the feature tree exists to subscribe. A stream built on demand would drop exactly the taps most worth counting.
- **Reminder copy is resolved in-process and re-queued at launch** - iOS's notification daemon resolves deferred keys against the system language and ignores the per-app Preferred Language. Full rationale in Features §3.21. The same goes for the day's goal a walk reminder states: it is formatted into the body when the request is queued, so the tank re-queues the schedule whenever the goal moves (Features §3.15). The trial reminder's copy is resolved the same way and is not re-queued, so a language switch during the free week leaves it in the old language.

---

## 10. Testing strategy

| Layer | Tool |
|---|---|
| Reducer logic | `TestStore` (TCA built-in) |
| UI snapshots | `swift-snapshot-testing` (pointfreeco) |
| Integration | `XCTest` + ephemeral `ModelContainer` |
| HealthKit flows | Mocked `HealthKitClient.test` impl with scripted samples |
| StoreKit flows | StoreKit Configuration files (`.storekit`) for local IAP testing |
| End-to-end (full app UI) | **XCUITest** (`PixfinUITests/`) on the iOS Simulator — drives the real built app through the accessibility tree (§10.1) |

**Coverage targets:**
- Every reducer has 80%+ branch coverage
- Every dependency has a `Test` implementation that's deterministic
- Critical user flows (onboarding, first tank, first IAP) get snapshot tests at every breakpoint
- Snapshot tests run across **iPhone + iPad size classes** AND **light + dark color schemes** (per Features §3.18 and Stack §3.4) — full device-mode matrix per view

**No real network in tests.** Everything is local + mocked.

### 10.1 End-to-end UI tests — XCUITest

Full-app UI tests run on the **iOS Simulator** via **XCUITest** — an Xcode UI Testing Bundle target, `PixfinUITests/`. This is the third testing layer: `TestStore` covers reducer *logic*, snapshot tests cover *rendered* views in isolation, and XCUITest drives the **real, fully-composed app** end-to-end through the iOS **accessibility tree**. The per-feature *authoring* conventions (the `AccessibilityID` registry, what to tag, scenario coverage) live in Conventions §13.5.

- **Target + test plan.** `PixfinUITests` is an Xcode target (not an SPM `.testTarget`), bundle id `app.rjlabs.pixfin.uitests`, xcconfig-driven like every other target. It runs under its own plan, `Tests/UITests.xctestplan` — a *second* plan on the Pixfin scheme, with `AllTests` (the fast unit/snapshot plan) staying default. **Run via Product → Test Plan → UITests, then ⌘U.** Keeping UI tests in their own plan keeps the slow, simulator-bound suite out of the fast feedback loop.
- **It builds the app.** XCUITest builds + launches the app under test itself (`TEST_TARGET_NAME = Pixfin`), so a run always reflects the current Debug source — no stale-install footgun.
- **SpriteKit is invisible.** The `TankScene` is custom-drawn (not in the accessibility tree), so the creature / water / steps bars can't be asserted directly — expose the SwiftUI controls *overlaying* the scene with identifiers, or assert via a screenshot. The scene animates forever; never wait on it settling.
- **Determinism — the DEBUG launch hooks.** Two complementary mechanisms:
  - **`UserDefaults` flags → the argument domain, with one catch.** `-flag NO` in `launchArguments` lands in `NSArgumentDomain` (the highest-precedence `UserDefaults` domain `@Shared(.appStorage(...))` reads) and resolves to the flag's **`false` default** reliably — no app code. But it **can't coerce a Bool `true`** (the string `YES` doesn't round-trip back into a Bool), so forcing a flag *off* is argument-domain, forcing it *on* is app-side. Onboarding forces `hasSeenOnboarding=false` (first-launch) this way.
  - **App-Group state + Bool-`true` → `UITestLaunchArgument`.** The argument domain can't reach the file-backed App-Group slices (`currentTank`, `lifetimeTanksStarted`, `iapEntitlements`). `UITestLaunchArgument` (in `SharedUI`, the contract both sides share) names the DEBUG flags; `AppLaunch.bootstrap()` applies them before `RootFeature` reads anything: `completeOnboarding` (direct `hasSeenOnboarding = true`), `resetTankState` (clear the tank slices → empty Tank), `premiumEntitlement` (unlock premium). More flags (e.g. hiding the DEBUG step buttons) slot in the same way. `PixfinUITestCase.launch(onboardingSeen:resetTankState:premium:)` wraps the flag-setting test-side.
  - **A flag set by hand in the scheme needs no `YES`, and that is a fix rather than a convention.** The flags are also useful outside a test run - putting `uitest-empty-gallery` on the Pixfin scheme is the fastest way to see the Gallery's first-run state - and Xcode's Run-arguments field takes one token per row, so what actually gets typed is a lone `-uitest-empty-gallery`, or a bare `uitest-empty-gallery` without the dash. Neither carries a value for `NSArgumentDomain` to parse, so both used to read back as `false` while looking correct in the scheme editor: the flag was a silent no-op and the dev gallery stayed seeded. `UITestLaunchArgument.isEnabled` now accepts all three spellings - the argument-domain Bool first, then either presence form off `ProcessInfo.arguments` - which the two hand-set screenshot flags it outlived had been hand-rolling separately. **The `AppDependencies` mocks still read their flags by raw key** (`uitest-deny-permissions`, `uitest-screenshot-progress` and the like) because that target can't import `SharedUI`, so those remain pair-form only.
  - **Premium — seed *and* swap the mock.** `premiumEntitlement` seeds `@Shared(.iapEntitlements) = .lifetime` immediately (no "not premium" frame) **and** `prepareDependencies`-swaps `MockSubscriptionServicePaidLifetimeTier`, so the async launch StoreKit reconcile re-derives `.lifetime` rather than overwriting the seed with the simulator's empty `currentEntitlements`. (`prepareDependencies` must run *first* in `bootstrap`, before any `@Dependency` resolves.)
  - **DEBUG mocks the system-permission services.** `MockHealthKitService` + `MockNotificationsService` (the `#if DEBUG` `liveValue`s, §2.4) return `true` from `requestAuthorization()` with **no OS dialog** - the live dialogs are non-deterministic (their outcome lives in system TCC state), so any test tapping a real permission CTA depends on the mock. The rating dialog is a no-op under `uiTestRun` too (`MockReviewPromptService`, swapped in by `prepareUITestDependencies`): a development build shows Apple's on every request, onboarding's rating page asks on every run, and it would sit over every tap after it.
- **Target deps + shared helpers.** The target links only **`SharedUI`** (for `AccessibilityID` *and* `UITestLaunchArgument` — the app↔test contract) and **`Models`** (domain enums like `SpeciesTheme`) — nothing else from the app. Selectors are the type-safe constants (`app.buttons[AccessibilityID.Onboarding.conceptNext]`), so a renamed value is a *build error*, not a silent mismatch. Repetitive plumbing lives in a base **`PixfinUITestCase`** (owns the `XCUIApplication`, the deterministic `launch(...)`, `tapButton` that scrolls-into-view) — **not** `AppTesting`, which is in-process `withDependencies` support for unit/snapshot tests that a black-box UI target can't use.
- **Accessibility audit available.** XCUITest can run `try app.performAccessibilityAudit()` per screen (contrast / hit-target / clipping / Dynamic Type) — a check no black-box runner offers. (Currently off on onboarding pending a contrast triage.)
- **VoiceOver is verified manually.** XCUITest reads the accessibility *tree* (confirming labels / identifiers exist and controls are reachable) but runs with VoiceOver **off** — it can't check the VoiceOver *experience* (heading navigation, focus movement on screen change, spoken order). Audit those with the **Accessibility Inspector** (Xcode → Open Developer Tool) and on-device VoiceOver; the authoring conventions are in Conventions §6.9.

---

## 11. Observability

| | |
|---|---|
| Analytics | PostHog EU Cloud (Frankfurt-hosted, GDPR-friendly, free tier) |
| Crash reporting | Sentry (free tier) |
| Logging | `OSLog` with subsystem `app.rjlabs.pixfin` |
| Performance | Instruments + MetricKit for production telemetry |

**PostHog setup:** the SDK is initialized by the live `AnalyticsService` (in the `Analytics` target) through a `PostHogAnalyticsProvider`, which forwards each `AnalyticsCommand` as a PostHog event (events by id with **typed** properties — numbers stay numeric and aggregate in queries — and screens through PostHog's native `$screen` event rather than a hand-rolled event name). It runs on both the iOS app and the watch app (each builds `Analytics`; the watch fires a `watch` screen view, a `watch_tank_viewed` glance and a `watch_log_delivered` event). The project token is defined once as `POSTHOG_PROJECT_TOKEN_PROD` in `Shared.xcconfig`; each target's `Release.xcconfig` sets `POSTHOG_PROJECT_TOKEN = $(POSTHOG_PROJECT_TOKEN_PROD)`, while `POSTHOG_PROJECT_TOKEN` is empty by default. It's bridged into each target's `Info.plist` as `PostHogProjectToken` and read at runtime. Debug builds register only the `ConsoleAnalyticsProvider` and never start PostHog; Release starts it only when the token is present. `ConsoleAnalyticsProvider` writes each command to the unified log at `.notice` (subsystem `app.rjlabs.pixfin`, category `analytics`, interpolated `.public`), so a Debug run's analytics can be followed without Xcode attached: `xcrun simctl spawn booted log stream --predicate 'subsystem == "app.rjlabs.pixfin" AND category == "analytics"'`. The token is a public client identifier embedded in the binary, not a secret.

**Six ids retired with the hard paywall (Features §3.16), and never to be reused** - older rows keep meaning what they meant: `encyclopedia_locked_section_tapped`, `gallery_cap_banner_tapped`, `gallery_free_cap_overlay_tapped`, `stats_unlock_tapped`, `morph_upsell_tapped`, and `tank_pill_premium_tapped` (which never shipped - the crown deliberately had no tap event of its own). Each named a freemium gate opening the paywall, and there are no freemium gates any more. The `card` parameter went with `stats_unlock_tapped`. What replaced the thirteen entry points is three: `onboarding_completed`, `launch_gate`, `new_tank_gate` - the moment the door shut rather than the thing that was behind it. The `paywall_*` funnel's four gate refinements (`theme`, `species_id`, `card`, `variant_id`, `morph_entry_point`) stop appearing with them, leaving `tank_id` / `tank_ordinal` as its only split.

**Five more ids and two properties retired with the colour-morph purchase, on the same rule:** `morph_purchase_tapped`, `morph_purchase_succeeded`, `morph_purchase_cancelled`, `morph_purchase_pending` and `morph_purchase_failed`, plus `has_credit` (was an unspent $0.99 credit in hand when the sheet opened?) and `has_bought_morph` (the buyer cohort on the paywall funnel). The morph is free to anyone who can open the app, so none of them describes anything - and **not one of the five ever fired**, since no Buy tap was recorded in the app's history. What is left of that funnel is a chooser's: `morph_offer_viewed` / `morph_offer_opened` as the denominators, `morph_variant_selected` for what anyone looked at, `morph_declined`, and `morph_applied` / `morph_reverted` as the outcomes.

**A seventh id is retired with the empty state, on the same never-reuse rule: `tank_create_first_tapped`.** It was the empty tank's "Create your first tank", one of two doors into the new-tank flow. There is no door on that side any more - a user with no tank opens straight onto the theme step (Features §3.0) - so nothing replaces it: **`theme_picker_viewed` is the top of that funnel now**, and its denominator is the tab being opened rather than a tap. `tank_start_new_tapped`, the completed tank's door, is untouched. Two consequences for reading history across the change. Rows before it hold a tap that no longer exists, so a funnel spanning both sides double-counts the entry unless it is filtered. And **`tank_viewed` stops firing for a tab with no tank entirely** - `TankView` is not built in that state - so the empty-state impressions that used to land there simply end; anything that divided by them (the retired Premium crown's rate, per §3.15) has a denominator that goes to zero rather than one that got smaller.

**Three more ids and a property retired with the last locks inside the app (3.0.0), on the same rule:** `theme_picker_locked`, `theme_picker_journey_locked` and `gallery_locked_biome_tapped` - a tap on a paid theme, scene or Gallery biome that a free user could not open - and `free_cap_applies`, the free gallery cap's flag on `gallery_viewed`. Under the hard paywall those locks drew only before StoreKit answered; every card and cell now opens for anyone who can see it, so those taps report as `theme_picker_selected`, `theme_picker_journey_selected` and `gallery_species_tapped` like any other.

**Seven more ids retired with Settings' subscription block (3.0.0), on the same rule:** `settings_subscription_tapped`, `settings_restore_tapped`, `settings_restore_succeeded`, `settings_restore_empty`, `settings_restore_cancelled`, `settings_restore_failed` and `settings_redeem_code_tapped` (Features §3.17). The first was the app's only cancel-intent signal, a subscriber opening Apple's manage sheet from the card, and nothing replaces it. Restores are reported by `paywall_restore_*` and `onboarding_restore_*`.

**Two ids retired with the offer of the monthly plan (3.0.0), on the same rule:** `paywall_recovery_shown` and `paywall_recovery_accepted`. The special offer replaced it, reported as `paywall_special_offer_shown` and `paywall_special_offer_closed` beside the funnel's own purchase events with `plan: yearly_discount` (Features §3.16).

**One id, a property and two `step` values retired with the old prices page (3.0.0), on the same rule:** `paywall_benefit_viewed` and its `benefit` property, which measured how far down the benefit rows a reader got, and `trial_offer` and `trial_reminder`, the two pages that sat before the prices in the TestFlight builds (Features §3.16). `position` lives on, on `paywall_creature_chosen` and `progress_card_viewed`.

**Three ids arrive with the same change: `theme_picker_continue_blocked`, `theme_picker_journey_continue_blocked` and `theme_picker_species_continue_blocked`.** Continue tapped with nothing chosen, on the three steps that stopped preselecting (Features §3.8). All carry `is_premium`; the scene and creature ones also carry `theme`, and the creature one carries `journey_id` like every other event on its step, because the scene is what the reader is looking at while they choose. They exist to price the change that produced them - dropping a seed makes Continue one tap further away, and this is the only measurement of what that costs. Read each against its step's own `*_viewed`, per tier.

**The naming step's empty field brings one id and one property (3.0.0).** `theme_picker_confirm_blocked` is Start tank refused for a blank name, tapped or reached through the morph sheet's Raise this one, carrying `theme_picker_confirmed`'s payload with no name in it - `variant_id` included when a morph is chosen, which is how a refusal through the sheet shows up; read it against `theme_picker_naming_viewed`. `used_suggestion` rides `theme_picker_confirmed` and `onboarding_companion_named`: whether the name kept is the suggestion the empty field showed, typed out. **`renamed` is retired and never reused**: it said whether the tour's naming page kept a name other than the species' own, which the field opened filled in with (Features §3.12).

**One id arrives with today's walk (Features §3.7.3): `tank_daily_walk_met`.** It fires when the tank cheers a met goal - at most once a day, and only when the loop plays in front of somebody, so it is never a background event and stays off the background allowlist. It carries the connect prompt's shape (`tank_id`, `tank_ordinal`, `day_number`) and **nothing about the walk itself**: today's steps and the goal are HealthKit-derived measurements, and a goal met at 3,000 and one met at 12,000 must look identical here. Read it against the days that had a `tank_viewed`.

**The Progress tab brings four ids and a screen, and retires the Stats sheet's (3.0.0).** `progress_viewed`, `progress_share_tapped`, `progress_connect_health_viewed` and `progress_connect_health_tapped`, each with `is_premium`, and `$screen: progress`; `stats_viewed`, `stats_share_tapped`, `stats_connect_health_viewed`, `stats_connect_health_tapped`, `tank_pill_days_tapped` (the Stats pill) and `$screen: stats` are retired and never reused. Replaced rather than renamed, because a tab is visited far more often than the sheet behind an unlabelled pill was opened, so the two histories are not one series. The tab's reach is the share of people with a `tank_viewed` who also have a `progress_viewed`, against the pill's 24 of 79 in the 60 days before it. `progress_steps_week_changed { weeks_ago }` counts moves of Your steps' week menu, carrying the week it lands on (0 this week, up to 3) and nothing of that week's steps; a choice of the week already on show reports nothing. `progress_activity_level_info_opened` counts opens of Activity level's info sheet, with no properties: the reader's band is a measurement of them. `progress_card_viewed { progress_card, position, is_premium }` is how far down the tab a visit reads: a card reports the first time in a visit it is half on screen, and a return reports the cards already on screen at once, so a card's reports over `progress_viewed` is the share of visits that reached it. Read it by `progress_card`, never by raw `position` across releases, since three cards are drawn only sometimes. The property is not `card`, which named the Stats cards on the retired `stats_unlock_tapped`: a property name is global, and one reused for another vocabulary mixes the two in one breakdown.

**The walk-reminders sheet kept every `water_reminders_*` id** when water reminders became walk reminders in 3.0.0 - all thirteen, from `water_reminders_viewed` to `water_reminders_dismissed`, the four auth events and the open-settings pair included - and the `water_reminders` screen name. The Swift cases were renamed (`walkRemindersViewed` and so on), the wire ids were not, because a rename would split the sheet's history in two for a cosmetic gain; **so rows before 3.0.0 are water reminders and rows from it are walk reminders**, which the app version on each row tells apart. `push_opened`'s `push_kind` gained `walk_reminder` for the new requests and keeps `water_reminder` for a tap on one an older build queued (Stack §9); a funnel over reminder opens has to take both.

**The trial reminder brings one id and one `push_kind`** (Features §3.6). **`trial_reminder_scheduled { authorized }`** fires when a free week's purchase queues the reminder, carrying the `paywall_*` funnel's properties so it splits by gate the way the purchases do; `authorized` is whether notifications were on at that moment, which is the share of free weeks the reminder can reach - not a count of reminders shown, since `add()` succeeds for an app the user has declined. Neither its time nor the companion's name leaves the device, and it is off the background allowlist, since a purchase is made in the foreground. **`push_opened { push_kind: trial_reminder }`** is a tap on it, which opens the tank as a walk reminder's does; a funnel over walk-reminder opens has to leave it out.

**Creature context is one payload, defined once and shared.** Five events answer "what was on screen": `tank_viewed`, `tank_progress_share_tapped`, `widget_opened`, `push_opened` and the wrist's `watch_tank_viewed`. They all carry the same five properties - `tank_id` · `species_id` · `journey_id` · `creature_stage` · `creature_stage_index` - because their whole value is being readable against each other: a widget tap and a tank view describing the same creature differently cannot be joined. The phone's four build it from `TankFeature.State.creatureContext`, which is why `AppRoot` can report a growth stage without linking `Progression`; the watch derives the same shape from its synced snapshot, and adds `day_number`, the day its glance draws on the wrist's own clock, because the wrist has it to hand while the phone would have to reach for a clock to say it. `tank_viewed` adds `sound_enabled` for the reason in Features §3.8.2 - it is the only event that can report the standing state of an opt-in preference rather than a flip of it - and carries that one even with no tank, since unlike the creature properties a preference always has a value. It also adds **`steps_segment`**, how many of the bar's growth segments are lit, present only while a tank is *active*. Nothing else reports the bar's position - `tank_archived_to_gallery` fires only on completion - so without it a tank whose owner is not walking emitted nothing at all. It is carried beside `creature_stage_index` rather than read off it because it names a different bar: the creature's ladder has one segment per stage transition while the journey paces its scenery on its own resolution, so a `steps_segment` equal to the stage is the correct reading and one equal to the journey's segment would mean the event had read the wrong bar. **The two used to part company on value as well** - the stage was floored by `Tank.highestStageIndexReached` and so could sit ahead of the bar - and since that floor was dropped they report the same number (Features §3.7.1). Rows recorded before then can legitimately show the stage ahead of the segment; later rows cannot, and one that does is a bug. Two things `steps_segment` is deliberately not. **Never a delta or a fraction:** a count of the user's steps is HealthKit-derived data that must not reach a third party, where which of five segments the bar draws is a fact about the screen. And **never a steps-access flag:** that answer arrives from an async HealthKit probe which resolves *after* this event fires - measured in production, every session, by 4ms to 706ms - so the property could only ever report the optimistic pre-probe default. `health_sync_authorization_changed`'s `granted` is where access is answered. **It is not the connect prompt's denominator, though an earlier version of this paragraph said so**: it fires once per process whether or not a tank exists, and the prompt needs an active one, so a session that onboards, declines Health and then starts a tank recorded its one `granted: false` on the empty state - under the onboarding paywall - and nothing when the prompt went up. The prompt now reports itself as **`tank_connect_health_viewed`**, on the appearances `tank_viewed` counts: beside that event whenever a report of the tank finds the prompt drawn, and from the access answer's own arrival when that answer is what puts the prompt on a tank screen someone is already looking at (`TankFeature.State.reduce(canReadSteps:)` returns it). It carries `tank_id`, `tank_ordinal` and `day_number`, and so does `tank_connect_health_tapped`, so the tap rate splits by how long a tank had sat stuck - without step access nothing on the tank moves at all. (It carried `water_segment` in that slot while water still grew the creature.) **Read it per distinct `tank_id` rather than as a raw ratio**: every sheet closing over the tank is an appearance, so one tank in a few minutes of ordinary use recorded seven impressions on a device log, and a raw rate mostly measures how often somebody opens sheets over it. The Progress tab draws the same prompt, as `progress_connect_health_viewed` and `progress_connect_health_tapped` (Features §3.19), but counts its impression once per visit rather than per appearance, since it has no tank to key on; its visit count is `progress_viewed`. **From builds through 2.1.2 `health_sync_authorization_changed` carries locked-device false negatives**: a probe that could not open Health's store reported `granted: false` - 48 of 421 background probes over 30 days, on 12 devices that all read `true` at other times - so before reading `false` as a denial rate, drop the `false` events recorded out of the foreground (classified the way the `tank_viewed` note below describes). Nothing real is lost that way, since a device that is genuinely denied also reads `false` on the launches its owner opens. Later builds report only a real answer (Features §3.3). **`tank_viewed` additionally carries `is_premium`, the standing tier of whoever is looking.** That is the one reading the property has everywhere it rides - the new-tank pickers, the Gallery, Settings, the Progress tab, the Encyclopedia and the morph funnel carry it too, `morph_applied` and `morph_reverted` among them as the tier of whoever made the change - and no purchase event carries it at all. (An earlier version of this paragraph called `tank_viewed` the only event carrying it, which was never true.) It rode `paywall_purchase_succeeded` too until that was read off a device log: there it was taken from the entitlement the success had just produced, so on every real purchase it was `true`, and a property constant in practice segments nothing. Worse than inert, it made one global property name mean two things - the viewer's standing tier here, "did this purchase grant" there - which is how a breakdown gets read wrong. Reading it off pre-base `state.entitlement` instead is the same tautology inverted, since every paywall entry point is gated on *not* being premium; the one non-constant case is a success whose derived entitlement is not premium, and the honest signal for that is the `delegate(.subscribed)` the reducer already refuses to send, not a flag on the event that fired anyway. **What it answers has changed with the hard paywall.** It was the Premium crown pill's denominator - the pill is gone, and with it every standing upsell inside the app. What it reports now is the **cohort**: a `tank_viewed` with `is_premium: false` is somebody inside their grace, seeing out the tank they were already running, since nobody else reaches this screen without paying (Features §3.16). That makes it the only measurement of how big the grandfathered population is and how fast it drains - and the rows before the change are not comparable with the rows after, because the same `false` used to mean a free user with a free tier. It is only ever recorded from an app somebody opened, since a tab that loads during a background relaunch reports nothing until the first activation (below). Carried on every tank view rather than only the active ones - like `sound_enabled` and unlike the bar segment, because an entitlement always has a value - which also splits every other tank-tab number by tier, something person profiles being off would otherwise make impossible. The one stale-read window is a fresh install whose CloudKit restore has not landed: the slice is persisted, so a normal launch reads last-known-good before the StoreKit reconcile confirms it, and `morph_button_tapped`'s copy of this property carries the same caveat. Two rules travel with it. **The stage is always both the id and the index**, matching `progression_creature_advanced` so the stage columns join - ladders run 3-7 stages, so `adult` is index 2 for an octopus and index 4 for a goldfish, and neither half reads alone. And **an absent tank means absent properties, never blank ones**: a `""` species would show up as its own species in a breakdown, and a zero index would read as a tank full of hatchlings.

**Archived creatures report journey and days-to-complete instead of a stage**, since a gallery record is terminal by definition - `tank_completion_share_tapped`, `gallery_entry_viewed`, `gallery_share_tapped` and `gallery_record_tapped` all carry `journey_id`, which on a species roster is the *only* axis that separates two raisings of one creature. The new-tank flow carries it too, from the journey step onward (`theme_picker_species_*`, `theme_picker_naming_viewed`, `theme_picker_confirmed`): no tank exists yet whose id could join those events to the `tank_created` that reports the journey, so dropping it there is what would make per-journey funnel drop-off unanswerable. **`is_premium` rides every step of that flow, from the button that opens it (`tank_start_new_tapped`) through `tank_created`**, where it used to stop after the journey step: the flow is a funnel read per tier (does a free user who meets four locked biomes still start a tank?), a step without the tier leaves that funnel with a split denominator and a merged numerator, and `theme` cannot stand in for it, since Freshwater is picked from both tiers. The button was among the last to get it, and its case is the same one a step further out: its denominator is `tank_viewed`, which already split by tier, and the flow's own first event cannot stand in for it, since the tab's root mount leads there as well. (`tank_create_first_tapped` was the other button and is retired - see above.) **The `paywall_*` funnel carries a third variant of this shape and is deliberately none of the above.** Its `theme`, `species_id`, `card`, `variant_id` and `morph_entry_point` describe **what gated the user** rather than what they are raising, so the tank rides every step as `tank_id` · `tank_ordinal` alone and its species, journey and theme are a join away on `tank_created`. `presentation` rides every step beside them and is neither gate nor tank: it is the shape the sheet took, which is why it is merged in next to the gate rather than folded into it. `acquisition_source` rides every step too, whichever gate opened the sheet, as it rides `onboarding_completed`: where the reader told the onboarding tour they heard about Pixfin, read from the tour's answers and absent where it never asked, the one channel split the funnel has without person profiles. No stage either, because the gate only goes up over no tank or a finished one, so the stage would be absent or the last one every time; Features §3.16 has the full reasoning. Don't normalise the three into one payload: they carry different things because they are answering different questions from targets with different reach - and on this one, reusing a name for the tank is what would make the event self-contradictory.

**A pushed screen's `*_viewed` event has to count what its `$screen` counts, and a pop is where the two come apart.** PostHog derives `$screen_name` from the most recent `$screen` and stamps it onto everything after, so a pushed destination announces one - and the hosting navigation stack is the only thing that can see which destination a pop *revealed*, while the payload belongs to the destination. The stack therefore announces the screen and tells the revealed destination to re-report itself (`screenReappeared`). **Every destination needs that, and the set grows silently**: the reveal switch is exhaustive, so a *new* destination cannot be forgotten, but an existing one gaining a route that reveals it compiles perfectly well. Both defects this has produced were exactly that shape - browsing the encyclopedia recorded four `screen: encyclopedia` against one `encyclopedia_catalog_viewed`, and the later colour-morph entry, pushed from the Varieties list that the species entry and the archived-creature entry both draw, broke both of them at once (nine `screen: species_detail` against five `species_detail_viewed`). When adding a screen, check what it is pushed *from*, not just where it sits.

**"Nothing can be pushed above it" is not a reason to skip the re-report, and that carve-out cost a third defect.** The morph entry sat in the no-report bucket on exactly that reasoning, which is true about *pops* and false about reveals: a **tab return** announces the stack's `currentScreen`, and that walks to the deepest destination - so parking on a morph entry and coming back to the tab announced the screen with no impression behind it (two `screen: morph_detail` against one `morph_detail_viewed` on a device log). It read the browse-to-wear rate high, since `morph_detail_viewed` is the denominator for `encyclopedia_wear_morph_tapped`. **A reveal is any way a destination comes back**, and the Gallery stack has three: a pop, a sheet dismissal, and a tab return. Every destination on it now re-reports, with no exceptions left to reason about.

**A pop is not the only reveal.** A **paywall or sheet dismissal** reveals whatever it was opened over, and a **tab switch** reveals whatever that tab was showing when it was left - the pushed screen whenever the user was mid-flow. Every one of those owes a `$screen`, and `AppFeature` hands the tab-switch case to the stack rather than deciding it, since only the stack can see whether the root or a pushed destination came back.

**A re-tap of the tab already selected is not a reveal, and reports nothing of its own.** SwiftUI writes that same tab back through the `TabView` selection binding - measured on the iOS 26.5 and 27.0 simulators - and TCA sends every binding write, so a re-tap announced the tab again: a second `screen: settings` and `settings_viewed` with nothing changed on screen. `AppFeature` now sends `tabAppeared` only when the selection changed (`onChange` on its `BindingReducer`). What a re-tap does change reports itself. Over a pushed screen it pops the stack to its root, writing the path or the `navigationDestination` binding a few milliseconds *after* the selection, so the stack's own pop reveal reports the root exactly as tapping back does - where before it, the re-tap announced the screen being popped, and on the Gallery re-reported it too. At a root it scrolls to the top, which is neither a new screen nor a new Progress visit. **Rows from 2.1.2 through 2.3.0 carry those re-taps.** Each shows up as a `$screen` repeating the one immediately before it, and from 2.2.0 a re-tap at a root also re-fired the tab's view event.

**The converse holds too: a screen that arrives covered reports nothing until it is revealed.** Finishing onboarding seats the guided paywall on the tank before the tab mounts, so the tab's own load happens under the sheet. It reported `$screen: tank` and `tank_viewed` regardless, and the stack's reveal reported both again when the sheet closed - so a fresh install counted its empty state twice, and put a `tank` screen on record for a view nobody could see while the paywall was up. `TankFeature` now reports nothing from a load or a restore re-report while a paywall is seated, and the reveal carries the tab's whole report. A reinstall is where the restore half matters: onboarding runs again, and the CloudKit restore races its paywall, so the reveal reads the restored tank as it is by then and reports it once. **A paywall presented after the load is untouched** - a completion detected at launch still reports the tank it found, which really was on screen before its paywall slid over it - provided the load happened in the foreground: one that waited for the first activation (next paragraph) finds the sheet already up by then and leaves the report to the reveal.


**Nor does a screen nobody opened, and a background relaunch is that case.** A HealthKit step delivery (Features §3.3) or a message from the watch relaunches a terminated app with nobody looking, and the scene connects and builds the tank tab anyway, so its load reported `$screen: tank` and `tank_viewed` on launches no user opened. PostHog on 2026-09-13 put **423 of the previous fortnight's 622 `tank_viewed`**, and 423 of 773 `$screen: tank`, in sessions that never reached the foreground. The same launches inflated active days and retention - one read counted 130 active days across 40 real users where only 95 held any interaction - and each would have been a Premium crown impression nobody saw. `TankFeature` now reports its load only while the scene is active, read off `isForeground`, which the view's `onChange(of: scenePhase, initial: true)` delivers before the `.task`-backed `.onLoad` runs. A load out of sight **owes** the report to the first activation (`launchReportOwed`), so a relaunch the user later opens is counted once, on that open, and one nobody opens is not counted at all. The owed report reads the tank as it is at that moment, steps a background delivery added included, so a CloudKit restore that lands before it adds no correction of its own; and a paywall seated in between - a completion reconciled at launch, or a background step delivery finishing the tank - leaves the report to the reveal, on the covered-screen rule above. An ordinary launch can take the owed path too, when the tab loads a moment before the scene finishes activating (in production the report and PostHog's `Application Opened` land within a few milliseconds of each other), and apart from the reconciled completion just described, the only thing that changes is that sliver of timing. **`tank_viewed` and `$screen: tank` from builds through 2.1.2 still carry those launches**, so filter them before comparing them with anything later: keep a report only when the device's latest lifecycle event before it is `Application Opened` rather than `Application Backgrounded`, or when an `Application Opened` follows it within two seconds, since a cold launch reports the tab a few milliseconds before PostHog records the open. **`widget_active` is gated too, by a different mechanism**: `AppFeature` asks for widget adoption at the scene's first activation instead of from the launch cascade the app delegate runs for every launch, so a launch nobody opens records nothing and one opened later records once (§7). **From builds through 2.1.2 it still includes background launches** - 238 of a fortnight's 299 events came from launches nobody opened - so filter it the same way before dividing it by `tank_viewed`. The What's New auto-present waits on the same activation (Features §3.22), and `whats_new_auto_presented` never shipped without it.

**That per-surface gating is now a backstop rather than the rule: the delivery layer itself is default-deny in the background.** Every surface above was gated one at a time, and the list only ever grew - the two `health_sync_*` events were still reaching PostHog from launches nobody opened as late as 2026-09-16, one device emitting the pair at 02:37 and again at 05:11 with no `Application Opened` between them and its last `Application Backgrounded` at 01:39. `AnalyticsServiceImpl.flush()` now reads the live application state once per batch and drops every command whose event is not `AnalyticsEventId.isDeliverableInBackground`. It is the complete choke point by construction: nothing in the app calls `track` / `screen` / `send` directly, so `enqueue` + `flush` is the only route a command takes to a provider - **keep it that way, because a caller that bypasses the flush bypasses the gate.** `.screen` is dropped outright, since a screen view is a claim that somebody is looking at it.

**It is an allowlist rather than a blanket drop, because two things genuinely happen while the app is backgrounded**: a creature growing, or a tank completing, off a HealthKit step delivery (the whole cascade - `progression_creature_advanced`, `progression_tank_completed` and the canonical `tank_archived_to_gallery`, which nothing can report afterwards; steps are the only thing that grows a creature and they arrive in the background as often as not). *(A third used to be the completion-push events, background-only by construction; they went with the push - Features §3.6.)* The second is **`offer_code_redeemed`** for a code redeemed while the app was closed: the transaction listener meets it at the next launch, that launch can be a background relaunch, and the listener finishes the transaction there, so it is never delivered again (§8).

**`default` is `false`, so a new event is gated until somebody decides otherwise**, which is the safe direction - a new event wrongly gated is missing data in one place, where a new event wrongly sent is the noise this removes - but it does mean the membership is a decision rather than something derivable, and `AnalyticsBackgroundDeliveryTests` pins the exact set so widening it shows up in a diff. **The per-surface gates stay, and are not redundant**: the delivery gate *drops*, while `TankFeature`'s owed report *defers* to the first activation, so a relaunch the user later opens is still counted once. Removing the owed report in favour of the delivery gate would turn those into no report at all. **The gate is Release-only**, and that is a deliberate asymmetry rather than an oversight: DEBUG's provider list is the console, so nothing leaves the device to gate, and wiring it there would put `UIApplication.shared` on a path any test can reach - the DEBUG `liveValue` is what a suite gets whenever it does not override `analyticsService`, and a `.xctest` bundle is not an app. The behaviour is covered by unit tests against a stub instead, which is better evidence than watching a console go quiet.

**Whether the revealed destination also re-reports its VIEW event is a per-stack answer, and the two stacks answer differently.** The Gallery's pushed destinations are **browse surfaces** - a roster appearing again really is a roster appearing again - so they re-report, and `gallery_viewed` and its siblings mean the same thing however the screen came back. The new-tank flow's four pickers are **the steps of a linear funnel**, so re-reporting a step the user is retreating through, or never left, would count it as another entry and inflate every conversion rate measured against it; that stack announces the screen and stops. The consequence is deliberate and worth knowing when reading the data: **`screen: theme_picker` legitimately out-counts `theme_picker_viewed`**, and the same for its three siblings. Revisit only alongside a decision about what those four steps should count.

**The morph-offer sheet was the one closure that announced nothing at all - not even a screen.** Every other reveal in the app announces one; this sheet is seated on Tank but opened from two places, so `TankFeature` could not own the case (closing it reveals the tank from the morph button and the pushed naming step from the creature-naming row) and the navigation stack had never been given it. `$screen_name` therefore kept reading `morph_offer` - or `paywall`, where the user had followed the premium line - for everything after: a device log recorded eight events that way in one session. The sheet also owes its OWN screen back when the paywall it opened over itself closes, which only it can see. **That one re-announces the screen and deliberately not `morph_offer_opened`**, which is the purchase funnel's impression: counting one open as two, for exactly the people who stopped to look at the paywall, would bias the measured conversion rate in step with the outcome.

**The ingestion region is EU, and deliberately not configurable.** `PostHogAnalyticsProvider.euHost` hardcodes `https://eu.i.posthog.com` (Frankfurt) instead of bridging it from a build setting, so no config edit can move user data to the US region. Pair the token with a project created in PostHog's EU region.

**Every default capture switch is turned off but one** in `PostHogAnalyticsProvider.configure(_:)`, because the SDK ships with most of them on and Pixfin's explicit event registry is the whole contract:

- `personProfiles = .never` — every event is anonymous and no person profile is ever built. `.identify` commands are dropped; nothing in the app sends one, since Pixfin has no accounts. **Consequence worth stating: with no person properties, anything you want to segment an event by has to ride on the event itself** — `is_premium` is carried explicitly wherever that split matters, rather than being available globally.

  **`has_bought_morph` was the sharpest case of that rule, and it retired with the purchase it measured.** The $0.99 morph existed to create payers rather than revenue (Features §4), so the only question worth asking was whether buyers subscribed *more* than matched non-buyers - a cohort comparison, which is exactly what no person property is available to express, so the flag rode on `paywall_viewed` and `paywall_purchase_succeeded`. It was derived rather than counted into a new slice, from `Tank.everPurchasedMorph` / `GalleryRecord.everPurchasedMorph`, which read the per-tank purchase map rather than the applied id so that a buyer who reverted stayed a buyer. All of it is gone with the price, and **the flag never once carried `true`**, because no morph was ever bought. The rule it illustrated stands: a split you want has to ride on the event.

  **`morph_entry_point` is the second one, and it exists for the same reason.** The offer sheet opens from three surfaces - the naming step, the tank's morph button (Features §3.7.1) and a variety's encyclopedia entry (Features §3.14) - and the tank button was built on the guess that a screen reachable any day converts better than one that opens once per fifteen-day tank. Every event in the funnel carries it, `morph_applied` included, so the three are comparable rather than summed - which is also why that event now reads the entry point off the sheet rather than hardcoding `tank`, as it did while the tank button was the only mid-tank surface. It used to ride the `paywall_*` funnel too, when a sheet's upsell line opened the paywall; that line went with every other in-app paywall route, so the value appears only on morph events. It is **its own property rather than folded into `source`**, which already means "which of three water-logging surfaces" - property names are global, and reusing one would mix two vocabularies in a single breakdown.
- `enableSwizzling = false` is the master autocapture kill switch (it also disables screen views, element interactions, rage clicks, session replay and surveys). The individual flags are set anyway so the intent survives someone re-enabling swizzling later.
- **`captureApplicationLifecycleEvents = true` — the exception, and a deliberate reversal.** It was off originally on the reasoning that the explicit registry is the whole contract. But it is notification-driven rather than swizzled, so it observes nothing about the UI; it just emits `Application installed / opened / updated / backgrounded`. Without those the app has no install count, no version-adoption read, and **nothing honest to anchor retention on** — every longitudinal question would have to use a product event as a proxy for "the user came back", which no product event actually is. They carry no PII, so the privacy position below is unaffected.
- `preloadFeatureFlags` / `sendFeatureFlagEvent` / `setDefaultPersonProperties` — all unused. `preloadFeatureFlags` matters most: left on, it fires a network request from `setup(_:)`, and launch-window work is exactly what produced this app's device-only startup stall.
- Crash autocapture (`errorTrackingConfig.autoCapture`) stays at its `false` default — Sentry owns crash reporting, and the property is unavailable on watchOS anyway.

**Privacy position.** A pseudonymous device UUID persists per install (PostHog's default anonymous id); that is what makes retention and cohort analysis work, and it was chosen over a rotating id for exactly that reason. It is not the IDFA, is never linked to third-party data, and is never shared with a data broker, so **no App Tracking Transparency prompt is required** — PostHog's own privacy manifest declares `NSPrivacyCollectedDataTypeTracking = false` for both data types it collects (`ProductInteraction`, `OtherUsageData`) and declares no tracking domains. In the PostHog project settings, GeoIP enrichment stays **on** and **"Discard client IP data"** is enabled alongside it: the country is resolved at ingestion and the raw IP is dropped immediately after, so the per-country breakdown the launch plan depends on survives while the actual personal data is never stored. Disabling GeoIP on its own would be the wrong lever — it stops the country lookup but leaves IPs stored, losing the data and keeping the liability. Note `$locale` is language-only (`en`, `pt`), so it cannot separate US from GB; `$timezone` is the device-derived country proxy, and App Store Connect per-territory downloads remain the authoritative source for install shares. The nutrition label declares Usage Data → Product Interaction as *Not Linked to You* and *Not Used to Track You*.

`AnalyticsTests` asserts this whole posture, so an SDK upgrade that flips a default fails the suite instead of quietly shipping collection the privacy stance forbids.

**Sentry setup:** crash reporting is started at launch by `CrashReporter.start()` (in `AppDependencies`), invoked on iOS via `AppLaunch.bootstrap()` (the `Root` product, from the `UIApplicationDelegate`) and on watchOS via `WatchLaunch.bootstrap()` (the `WatchUI` product, from `PixfinWatchApp.init()`) — each app target links only its top package product, so the entry points never import the SDK directly. The production DSN is defined once as `SENTRY_DSN_PROD` in `Shared.xcconfig` (assembled with a `$(SENTRY_DSN_SLASH)` variable because xcconfig treats a literal `//` as the start of a comment); each target's `Release.xcconfig` sets `SENTRY_DSN = $(SENTRY_DSN_PROD)`, while `SENTRY_DSN` is empty by default so Debug builds never report. It's bridged into each target's `Info.plist` as `SentryDSN` (the app and watch each ship a partial Info.plist for the key) and read at runtime. `sendDefaultPii` is off and HealthKit data is never sent. The DSN is a public client ingestion key, not a secret. On iOS it also turns on Sentry's MetricKit integration (`enableMetricKit`, off by default before Sentry 10; watchOS has no MetricKit), which forwards iOS's own hang, CPU-exception and disk-write reports. The hang reports are the point: they carry stacks sampled across the whole hang, while Sentry's own hang tracker takes one snapshot when it detects a hang, and in a hang that stutters rather than freezes, that snapshot can land after the main thread has recovered and show it idle. The first hang reported on 2.3.0 did exactly that. Apple's privacy label counts hang data as Performance Data, and Sentry's existing hang reports already are.

**Diagnostic logging (device / TestFlight):** a Release-only or device-only bug can't be inspected with `print` or the Xcode debugger — a TestFlight build runs detached, and the simulator doesn't reproduce device-only behaviour (it no-ops several system frameworks; e.g. `WCSession` activation is a no-op without a paired watch). The only window in is **unified logging via `os.Logger`**, read back from a tethered device in **Console.app**. Conventions for a temporary probe:

- **`os.Logger`, never `print`.** `print` output never leaves the process on a detached build; `Logger` lines flow into the unified logging system and surface in Console.app (and `log stream` / `log collect`).
- **Dedicated subsystem + category** — `Logger(subsystem: "app.rjlabs.pixfin", category: "diag")`: the subsystem matches the app's `OSLog` subsystem, and a distinct `diag` category filters probes apart from framework noise. Assign it to one `private` greppable constant (e.g. `pxDiag`) so every probe is trivially found and removed.
- **Log at `.notice` or higher.** `.debug` and `.info` are memory-only and dropped on device unless a `log` / debugger session is actively streaming — they will **not** appear in an after-the-fact Console.app capture. `.notice`, `.error`, and `.fault` persist to the on-disk store and survive. Use `.notice` for routine probe lines, `.error` for the failure branch.
- **Mark every interpolated value `privacy: .public`.** Unified logging redacts dynamic values to `<private>` on a non-development build; without it your numbers and flags are unreadable. e.g. `pxDiag.notice("step \(n, privacy: .public)")`. Safe only because probes carry no PII — never log HealthKit data or user content (per the privacy stance below).
- **Reading them** — Console.app → select the tethered device → filter `subsystem:app.rjlabs.pixfin` (and/or `category:diag`) → reproduce. Terminal equivalent: `log stream --predicate 'subsystem == "app.rjlabs.pixfin"'`.
- **Always temporary.** Probes are scaffolding, never shipped: gate the batch behind the one greppable marker and strip it once the bug is understood. A shipping build carries only the structured `AnalyticsCommand` events and Sentry crash reports above — no ad-hoc `diag` logging.

This pattern is exactly how the device-only "stuck tank" launch freeze was diagnosed: heartbeat probes across the cooperative pool, GCD, and the store's effect runtime isolated the stall to a launch-window `WCSession` activation that only a tethered-device log capture could reveal (the simulator no-ops it).

**Privacy stance:**
- No PII collected. Ever.
- Analytics events are anonymous and aggregated (`tank_completed`, `iap_purchased`, etc.).
- App Tracking Transparency: not required (no IDFA usage).
- Of the onboarding tour's answers, only those saying nothing about the reader's body, and none in their own words, ride analytics: where they heard about Pixfin, their obstacles, whether and why they gave up other apps, where their companion should live, when they can walk (the option, never the time), and the companion's species - never the companion's name, their goals or their activity level (`OnboardingProfile` says which).
- Privacy nutrition label: "Data Not Collected" preferred. If we add anything, it's the bare minimum for crash reporting.

---

## 12. Conventions

### 12.1 Naming conventions
- Reducers: `*Feature` (e.g. `TankFeature`)
- Views: `*View` for SwiftUI, `*Scene` for SpriteKit
- Dependencies: `*Client` (e.g. `HealthKitClient`)
- TCA actions: nested enum, namespaced (`.tank(.creatureTapped(id))`, `.alert(.dismissed)`)
- Creature image assets: `<Species.id>-{hero | <GrowthStage.id> | photo}`, all kebab-case, `Species.id` / `GrowthStage.id` used verbatim (full contract in §5.3.1)

### 12.2 File layout per feature

Each feature is its own SPM target under `Sources/`. The folder and SPM target name drop the `Feature` suffix; the reducer type and Swift file names keep it (per §12.1):

```
Sources/Tank/
├── TankFeature.swift          // reducer (State, Action, Reducer body) — internal types stay `internal`
├── TankFeature+State.swift    // state extension if it gets large
├── TankFeature+Action.swift   // action extension if it gets large
├── TankFeature+Effects.swift  // effect helpers
├── TankView.swift             // SwiftUI entry — `public` so the parent target can mount it
├── Views/
│   └── ...subviews
└── Resources/                 // optional — only if the feature owns a String Catalog or asset
    └── Tank.xcstrings
```

Public API surface is intentionally narrow: only the `Reducer` type and its top-level `View` are `public`. State / Action are `public` because parents need to compose them, but their stored properties stay `internal` (or `package` once that becomes ergonomic).

Tests live in a sibling test target whose folder name also drops the suffix:

```
Tests/TankTests/
├── TankFeatureTests.swift
└── __Snapshots__/
```

---

## 13. External Swift Packages

Pinned in the root `Package.swift` and made available to internal targets that declare them as dependencies (e.g., every feature target depends on `ComposableArchitecture`; the `Analytics` target depends on PostHog via its live `AnalyticsProvider`; `AppDependencies` depends on Sentry (gated to iOS + watchOS via a platform condition)):

| Package | Purpose |
|---|---|
| [pointfreeco/swift-composable-architecture](https://github.com/pointfreeco/swift-composable-architecture) | TCA framework |
| [pointfreeco/swift-sharing](https://github.com/pointfreeco/swift-sharing) | Persistence + cross-target shared state (`@Shared`) |
| [pointfreeco/swift-snapshot-testing](https://github.com/pointfreeco/swift-snapshot-testing) | Snapshot tests |
| [pointfreeco/swift-dependencies](https://github.com/pointfreeco/swift-dependencies) | Dependency injection (TCA dep) |
| [PostHog/posthog-ios](https://github.com/PostHog/posthog-ios) | Analytics (EU Cloud) |
| [getsentry/sentry-cocoa](https://github.com/getsentry/sentry-cocoa) | Crash reporting |

**No Firebase. No AdMob. No ad-network SDK of any kind.** Pixfin is permanently ad-free (per Features §4 and §5 principle 6), so the entire Google Mobile Ads + UMP + ATT surface is omitted from the dependency graph.

---

## 14. Security posture

- **Keychain** for any sensitive data (none expected in v1; placeholder for future auth).
- **App Transport Security**: enforced default (HTTPS only).
- **Third-party SDKs are minimized:** PostHog (anonymous analytics, EU-hosted, every autocapture disabled) and Sentry (crash reporting). No advertising SDKs, no social SDKs, no Firebase, no third-party authentication.
- **No advertising, no tracking, no IDFA access.** Pixfin is permanently ad-free (per Features §4). No AdMob, no UMP, no ATT prompt. App Store Privacy Nutrition Label declares "Data Not Used to Track You."
- **No remote configuration.** All app behavior is hardcoded in the binary. No remote feature flags, no remote A/B tests, no remote kill switches. Eliminates network-dependent config-failure modes, reduces attack surface, and keeps the app fully functional offline. Behavior changes ship via App Store updates only.
- **HealthKit data is never sent to analytics, crash reporting, or any other third party.** Stays on-device or in the user's own iCloud (CloudKit private database).
- **IAP receipts**: validated on-device via StoreKit 2 — no receipt-validation server.

---

## 15. Open questions / decisions to revisit

- [x] **In-app review prompt timing** (RESOLVED): the onboarding tour's rating page asks first, a second after it arrives and before any price (Features §3.10); the tank asks second, firing `AppStore.requestReview(in:)` after the user's first tank completion AND ≥3 active days since install. Debounce to play after the gallery save animation completes - don't interrupt the celebration moment. Subsequent prompts: at the 5th tank completion (≥30 active days since install), then on the 1-year install anniversary. Apple rate-limits to 3 prompts per 365-day window automatically.

- [x] **CloudKit sync** (DONE): implemented, verified on a real device, and the `MirroredValue` schema is deployed to Production. The irreplaceable slices (`currentTank`, `galleryRecords`, `daysActive`, `lifetimeTanksStarted`, `planStartedOn`) mirror to the user's private DB in RELEASE and restore on launch; DEBUG persists the same slices locally. See §5.2 for the implementation. Open follow-ups: continuous account observation + a sync-status UI (both optional polish), and mirroring `userSettings` / `soundEnabled`.

---

## 16. Release automation (fastlane)

TestFlight builds are cut by a single **fastlane** lane — `fastlane beta` — that bumps the build number, archives a Release build, uploads it to App Store Connect, and commits the bump once the upload has succeeded. It is **local and on-demand**: there is no CI server, so the solo-dev workflow runs it from the project root when a build is ready. fastlane is installed via **Homebrew** (`brew install fastlane`), which bundles its own modern Ruby — independent of the deprecated macOS system Ruby — so it stays current and runs simply as `fastlane beta`.

### 16.1 The `beta` lane

Six steps, in order (`fastlane/Fastfile`):

1. **Read HEAD** - its date, short hash and message become the build's "What to Test" note (§16.2).
2. **Bump** `CURRENT_PROJECT_VERSION` in `App/Configs/Shared.xcconfig` by 1 - written to the working tree, deliberately **not** committed yet.
3. **Build** a Release archive — `build_app` with `export_method: "app-store"`, `clean: true`, scheme `Pixfin`, workspace `RJLabs.iOS.Pixfin.xcworkspace`.
4. **Upload** to TestFlight — `upload_to_testflight`, `skip_waiting_for_build_processing: true` (uploads and returns; App Store Connect finishes processing in the background).
5. **Set the note** on the uploaded build, through the App Store Connect API directly (§16.2).
6. **Commit** only the xcconfig, message `Bump build number to <N>`.

The lane is **release-only — it does not run the test suite** (TestStore / snapshot / XCUITest stay in Xcode per the dev workflow, §10).

**The commit is last, and the ordering is the design rather than an accident.** It used to be second - bump→commit→build→upload, on the reasoning that the commit records exactly what shipped - but a number committed *before* the archive exists records what was *attempted*, so every failed build left a build number in git history that never reached TestFlight. A build or upload failure now reverts the xcconfig (`git checkout --`) and re-raises, so the working tree is left exactly as it was and history only ever contains numbers that actually reached App Store Connect. *(Build-number gaps are harmless to TestFlight either way - this is about git history being readable, not about the numbering.)*

**Step 5 is the one failure that does not revert.** It runs after the upload has already succeeded, so it warns and keeps the bump: the build is on App Store Connect, and reverting the number would collide the next upload.

> **Directory gotcha (encoded in the Fastfile).** fastlane runs lanes with the working directory set to the `fastlane/` folder, *not* the repo root. Raw `File` / `git` paths — the xcconfig edit and `git_commit` — are resolved against the project root (the `fastlane/` parent) via a `project_root` helper; only gym's auto-detected workspace is repo-root-relative for free.

### 16.2 The "What to Test" note

A build's Test Details in TestFlight is the HEAD commit, formatted:

```
2026-09-11 d956b6b

Rebuild the Japanese and Traditional Chinese keyword fields

Both fields were carrying tokens with popularity below the measurable floor -
demand exists but sits under the threshold, so they occupy characters and reach
nobody. …
```

Date (`%ad`, `--date=short`), short hash, blank line, then the **whole commit message** - subject *and* body, not the subject alone. The body is where this repo keeps the reasoning for a change, so a note carrying only the subject says less than the commit it names; the hash is what lets a build sitting on a device be traced back to a tree.

**HEAD is read at the top of the lane, before the bump.** The build-number commit is the last thing the lane does (§16.1), so HEAD stays the real change for the whole build and upload - read at the end instead, the note would describe the bump commit.

**Trailers are dropped.** `Co-Authored-By:` and friends are git bookkeeping, not something a tester reads. `strip_trailers` uses git's own definition of the block: the last blank-line-separated paragraph, and only when *every* line in it is a `Token: value` trailer. Matching line-by-line from the end would eat a prose paragraph that happens to close on a line like "Note: …", and a single-paragraph message is left alone outright, because a subject such as `Fix: the thing` is a subject rather than a trailer.

**The note is capped at 4000 characters** - App Store Connect's limit on a beta build localization's `whatsNew`. That is a live constraint rather than a theoretical one: commit bodies here routinely run to two or three thousand characters. Over the limit the note is truncated with an ellipsis rather than rejected at upload.

**Setting it needs a direct API call, because pilot's `changelog:` silently applies nothing.** `upload_to_testflight(changelog:)` is passed anyway - it is the documented path and costs nothing - but it was observed leaving "What to Test" empty on our builds with `skip_waiting_for_build_processing` both `true` and `false`. So `set_what_to_test!` mirrors pilot's own `post`/`patch_beta_build_localizations` calls through Spaceship, polling up to ten minutes for the build to appear on App Store Connect and raising loudly rather than no-opping.

### 16.3 Build number lives in the xcconfig — every Apple target inherits it

The build number is **`CURRENT_PROJECT_VERSION` in `App/Configs/Shared.xcconfig`**, not the pbxproj or an `Info.plist` — so the stock `increment_build_number` / agvtool actions don't apply, and the lane edits the xcconfig text directly. Every Apple target (**App, Widget, Watch, WatchWidget**) declares `CURRENT_PROJECT_VERSION = $(CURRENT_PROJECT_VERSION)` in its pbxproj build settings, inheriting that one shared value, so all four `CFBundleVersion`s move together on every bump.

**This is load-bearing for upload.** App Store Connect rejects a build whose app-extension `CFBundleVersion` differs from its parent app's — *"The CFBundleVersion of an app extension ('1') must match that of its containing parent app ('9')."* A target left at Xcode's hardcoded default (`CURRENT_PROJECT_VERSION = 1`) breaks this, because a pbxproj value overrides the xcconfig. (`WatchWidget` shipped with that default and had to be pointed back at `$(CURRENT_PROJECT_VERSION)`.) The `PixfinUITests` target intentionally stays at `1` — a test bundle is never embedded or uploaded, so it can't trip the check.

### 16.4 Auth — App Store Connect API key, no secrets in the repo

Upload authenticates with an **App Store Connect API key** — a *team* key with the **App Manager** role (least privilege that still covers build upload + TestFlight management). The lane (`app_store_connect_api_key`) reads three values from the environment:

| Env var | Value |
|---|---|
| `ASC_KEY_ID` | key id (also the `.p8` filename suffix) |
| `ASC_ISSUER_ID` | issuer id (top of the API Keys page) |
| `ASC_KEY_FILEPATH` | absolute path to `AuthKey_<id>.p8` |

They're supplied through a **gitignored `fastlane/.env`**, which fastlane auto-loads every run — no `export` needed. The `.p8` itself lives **outside the repo** (`~/.appstoreconnect/`); `.gitignore` additionally covers `*.p8` and `.env` as a backstop. No credential is ever committed, consistent with §14's secrets posture. (Apple-ID auth is the documented fallback in the Fastfile header.)

### 16.5 Files + environment

| File | Role |
|---|---|
| `fastlane/Fastfile` | the `beta` lane + its `bump_build_number!` / `head_commit_changelog` / `set_what_to_test!` / `project_root` helpers - and every marketing lane too (Part IV) |
| `fastlane/Appfile` | `app_identifier` = `app.rjlabs.pixfin` (the Release bundle id) |
| `fastlane/.env` | gitignored credentials (Key ID + key path pre-filled; Issuer ID pasted in) |

**Install:** `brew install fastlane`. Homebrew's formula bundles its own Ruby 3.x, so fastlane stays on the latest release and is independent of the deprecated macOS system Ruby (2.6) — no Bundler, no Gemfile.

---

## 17. Source

This stack reflects:
- TCA architecture mandate (user requirement, 2026-04-25)
- Feature requirements documented in `Features`
- iOS dev experience profile (10 years Swift, senior level — per user memory)
- Design principles in §5 of `Features`

Update this document whenever an architectural decision changes — don't let it drift from the actual codebase.


---

# Part III: Conventions

> **About the worked examples.** Many code samples below use `ExampleFeature`, `ExampleView` and `ExampleRepository` as the example feature, sheet and repository. They are deliberately fictional — nothing in the codebase is named that — so the samples illustrate the pattern without ever going stale against a real type.

> Conventions every feature in Pixfin must follow. Pair this with Stack §4 (per-feature SPM targets) and §12 (naming conventions).

---

## 1. The five rules

Every feature in Pixfin must obey these. The rest of the document explains how.

1. **Stored properties in `State` are `internal` (default access).** Sibling features in the same package can read but only the reducer body inside the feature mutates them. Tests reach state directly via `@testable import`. No `fileprivate` wall — it broke `TestStore`'s exhaustive `send/receive { $0.foo = ... }` style without buying real encapsulation, since cross-feature isolation already comes from per-feature SPM targets (Stack §4).
2. **A parent never writes to child state directly.** It calls a `mutating` reduce method the child exposes, or it presents/dismisses the child via `@Presents`. Convention, enforced in code review — the access modifier alone doesn't stop it.
3. **A child talks to its parent only through `case delegate(Delegate)`.** Children never import or read parent state. Delegate cases name *what happened* in the child's vocabulary, not what the parent should do.
4. **Navigation stacks are their own feature.** A `*NavigationStackFeature` owns a `Path` enum + the root feature's state, and is the only place that intercepts cross-screen delegate actions.
5. **Side effects live in `@Dependency` clients** — `*Repository` for data, `*Mapper` for translation, `*Service` for orchestration of platform APIs. Reducers never call them inline; they always go through `.run`.

---

## 2. Anatomy of a feature

Every feature is one Swift file: `<Name>Feature.swift`. It declares one `@Reducer` struct containing `State`, `Action`, optionally `Delegate`, the `@Dependency` declarations, and the `body`. The accompanying SwiftUI `View` lives in the same file (`<Name>View`). Split into `+State` / `+Action` extensions only when the file passes ~600 lines.

```swift
import ComposableArchitecture
import SwiftUI

@Reducer
struct ExampleFeature {

    @ObservableState
    struct State: Hashable {
        // 1. Identity / configuration — let
        let entryDate: Date

        // 2. Loaded data — var
        var entries: [ExampleEntry]
        var isLoading: Bool

        // 3. Editable form fields — var
        var draftAmount: Int
        var isAmountValid: Bool

        // 4. Presented children — @Presents var
        @Presents var paywall: PaywallFeature.State?

        // 5. Inline alerts — embedded reducers
        var errorAlert = ErrorAlert.State()

        // 6. Derived/computed
        var canSave: Bool { isAmountValid && draftAmount > 0 }

        // 7. The init is the public surface for parent construction
        init(entryDate: Date = Date()) {
            self.entryDate = entryDate
            self.entries = []
            self.isLoading = false
            self.draftAmount = 0
            self.isAmountValid = true
        }

        // 8. Validation lives on State, called from the reducer
        mutating func validate() {
            isAmountValid = draftAmount > 0 && draftAmount <= 5_000
        }
    }

    enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case errorAlert(ErrorAlert.Action)
        case paywall(PresentationAction<PaywallFeature.Action>)

        case onLoad
        case load
        case loadComplete(Result<[ExampleEntry], Error>)
        case save
        case saveComplete(Result<ExampleEntry, Error>)

        case delegate(Delegate)
    }

    enum Delegate: Equatable {
        case saved(ExampleEntry)
        case dismissed
    }

    @Dependency(\.exampleRepository) var exampleRepository

    var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(\.errorAlert, action: \.errorAlert) { ErrorAlert() }

        Reduce { state, action in
            switch action {
            case .onLoad, .load:
                state.isLoading = true
                return .run { [date = state.entryDate] send in
                    await send(.loadComplete(
                        Result { try await exampleRepository.entries(on: date) }
                    ))
                }

            case .loadComplete(.success(let entries)):
                state.isLoading = false
                state.entries = entries
                return .none

            case .loadComplete(.failure(let error)):
                state.isLoading = false
                return .send(.errorAlert(.show(
                    title: L10n.Common.Error.failedToLoad,
                    message: error.localizedDescription
                )))

            case .save:
                state.validate()
                guard state.canSave else { return .none }
                state.isLoading = true
                return .run { [date = state.entryDate] send in
                    await send(.saveComplete(
                        Result { try await exampleRepository.add(on: date) }
                    ))
                }

            case .saveComplete(.success(let entry)):
                state.isLoading = false
                return .send(.delegate(.saved(entry)))

            case .saveComplete(.failure(let error)):
                state.isLoading = false
                return .send(.errorAlert(.show(
                    title: L10n.Common.Error.saveFailed,
                    message: error.localizedDescription
                )))

            default:
                return .none
            }
        }
        .ifLet(\.$paywall, action: \.paywall) { PaywallFeature() }
    }
}
```

The view goes immediately below the reducer in the same file. Keep it `internal` (or `public` for parents to mount it — see §11).

---

## 3. State: `internal` (default), with conventions instead of access walls

> **Stored properties in `State` are unmarked (default `internal`).** Cross-feature isolation comes from per-feature SPM targets (Stack §4) — sibling features can't `import OnboardingFeature` unless it's in their `dependencies:` list. We rely on the package boundary, not on `fileprivate`, for isolation.

Why default access (and not `fileprivate`):
- **`TestStore` exhaustive testing works.** Closures like `await store.send(.foo) { $0.bar = 1 }` need write access to State stored properties. `fileprivate` silently breaks this; tests have to fall back to `exhaustivity = .off` + `#expect(store.state.x == ...)` spot-checks, which is strictly weaker.
- **`@testable import` reaches state directly.** No need for a parallel layer of "test-only read accessors" duplicating every property under a different name.
- **The package boundary is the real wall.** A feature target only exports `public` symbols, so anything `internal` (the State stored properties) is invisible to other targets regardless. Adding `fileprivate` on top is a second wall *inside* the same module, which only blocks the reducer's own tests and view layer — exactly the consumers that *should* see the state.
- **Refactor safety still holds.** Renaming an `internal` property only ripples within the same target; cross-target uses are blocked by the target boundary.

Example — a detail feature loads its model, exposes form fields, and presents a child sheet:

```swift
@ObservableState
struct State: Hashable {
    let tankId: UUID
    var tank: Tank?
    var mode: ScreenMode
    var isCompleted: Bool
    // ...
    var name: String
    var startedAt: Date
    @Presents var paywall: PaywallFeature.State?
}
```

**The conventional surface on `State`:**
- `public init(...)` — used by the parent to construct child state from another target
- `public mutating` methods (see §4) — used by the parent to apply small edits to the child without going through an action round-trip
- `public func` methods that return `Effect<Action>` (see §4) — used by the parent to ask the child to do work
- Stored properties stay `internal` (unmarked). They're reachable inside the feature target (reducer body, view, tests) but invisible from sibling features.

**Convention layered on top of the compiler:**
- The reducer body is the only place that mutates state. Don't write a `mutating` helper on `State` just because you can — actions are the contract.
- Parents that need to push values into child state go through hand-picked `mutating reduce(...)` methods (§4), never raw property writes.
- These are code-review rules, not compiler rules. The fileprivate wall used to enforce convention #1 mechanically, but it broke testing in exchange — net negative.

---

## 4. Parent → child mutation: `mutating` reduce methods, not direct writes

When a parent needs to push a value into already-presented child state — for example, a navigation pop returning a `Theme` selection to a `TankFeature` form — the parent **does not** write to `state.path[id:].tankDetails.theme = theme` directly. The child's stored properties live in a different SPM target; cross-target writes aren't part of the public API surface. Even within a single target, raw property pokes from the navigation feature into a presented child's state are forbidden by convention.

Instead, the child publishes a small `mutating func reduce(...)` on `State` for the specific edit the parent is allowed to make:

```swift
@ObservableState
struct State: Hashable {
    var theme: Theme?
    // ...

    public mutating func reduce(theme: Theme?) {
        self.theme = theme
    }
}
```

The parent calls it from its own reducer:

```swift
// In TankNavigationStackFeature
case .path(.element(let id, action: .themePicker(.delegate(.selected(let theme))))):
    state.path.pop(from: id)
    guard let lastId = state.path.ids.last else { return .none }
    state.path[id: lastId, case: \.tankDetails]?.reduce(theme: theme)
    return .none
```

Same shape for "ask the child to fetch":

```swift
@ObservableState
struct State: Hashable {
    // ...
    func fetch() -> Effect<GalleryListFeature.Action> {
        .merge(.send(.loadStats), .send(.fetch))
    }
    func refreshEntitlement() -> Effect<GalleryListFeature.Action> {
        .send(.refreshEntitlement)
    }
}
```

Parent invocation:

```swift
case .settings(.path(.element(_, action: .subscription(.delegate(.subscribed))))):
    state.gallery.path = .init()
    return state.gallery.gallery.fetch().map { .gallery(.gallery($0)) }
```

**Rules of thumb:**
- The reduce method takes only the values being applied — never the whole parent's state, never the action.
- Name it after *what changes* (`reduce(address:)`, `reduce(contract:)`), not after the trigger.
- Returning `Effect<Self.Action>` is fine; the parent maps it into its own action space.
- Do **not** add a generic `mutating func reduce(_ apply: (inout Self) -> Void)`. That defeats the encapsulation.

---

## 5. Child → parent communication: the `Delegate` action

> A child feature has exactly one channel to its parent: `case delegate(Delegate)`. Anything else couples the two and prevents per-feature SPM extraction.

The pattern:

```swift
enum Action: BindableAction, Sendable {
    case binding(BindingAction<State>)
    // ... internal actions ...
    case delegate(Delegate)
}

enum Delegate: Equatable {
    case saved(ExampleEntry)
    case dismissed
    case deleted
}
```

The reducer emits delegate cases from leaf success/failure paths and **never handles them itself** — only the parent does.

```swift
case .saveComplete(.success(let entry)):
    state.isLoading = false
    return .send(.delegate(.saved(entry)))

case .deleteComplete(.success):
    state.isLoading = false
    return .send(.delegate(.deleted))
```

The parent listens at the presentation seam:

```swift
// In TankFeature, after presenting the paywall
.ifLet(\.$paywall, action: \.paywall) { PaywallFeature() }

// In the reduce body
case .paywall(.presented(.delegate(.subscribed))):
    state.paywall = nil
    state.themePicker = .init()
    return .merge(.send(.refreshEntitlement), .send(.loadGatedThemes))
```

**Naming `Delegate` cases — non-negotiable rules:**
- **Past-tense or noun phrases that name an event.** ✅ `saved(Entry)`, `deleted`, `subscribed`, `themeChanged`. ❌ `closeAndRefreshList`, `tellParentToOpenPaywall`.
- **Speak the child's vocabulary, not the parent's.** The child does not know which parent presents it; multiple parents may. `PaywallFeature.Delegate.subscribed` works for `ThemePickerFeature` and for `SettingsFeature` alike.
- **Carry just enough payload to be useful.** Pass the saved entity if downstream consumers will use it; pass nothing if a re-fetch is cheaper than a stale snapshot.
- **`Delegate: Equatable`**, never `Sendable`-only. Equatability lets `TestStore.receive(\.delegate.saved)` work cleanly.

**Side rule — the `@Presents` dismiss-after-delegate dance.** When the parent reacts to a delegate, it usually also needs to dismiss the child. Do this explicitly and synchronously by setting the optional to `nil`:

```swift
case .paywall(.presented(.delegate(.subscribed))):
    state.paywall = nil          // ← dismiss
    state.themePicker = .init()  // ← present next
    return .merge(...)
```

Don't rely on the child to dismiss itself by sending `.delegate(.dismissed)` and hoping the parent gets there. For navigation-stack flows (e.g. a pushed sheet emits `.delegate(.deleted)`), the parent both pops and applies the change in one place — see §7.

---

## 6. Bindings: `BindableAction` + `BindingReducer`, not manual `Binding(get:set:)`

> When a SwiftUI view drives state — text fields, toggles, date pickers, sheets dismissed by setting an item to `nil`, alerts driven by a `String?` error message — wire it through TCA's binding pipeline. **Never** construct `Binding(get:set:)` by hand inside the view. The manual form bypasses the reducer's binding pipeline, makes tests asymmetric, and silently breaks under `@ObservableState`.

### 6.1 The pattern

Three pieces work together:

1. **`Action: BindableAction`** with `case binding(BindingAction<State>)` at the top of the enum.
2. **`BindingReducer()` at the start of `body`** — applies all binding writes to state automatically.
3. **`@Bindable var store` in the view** — projects each `State` property into a `Binding<T>` via `$store.<property>`.

```swift
@Reducer
struct ExampleFeature {

    @ObservableState
    struct State: Hashable {
        var draftAmount: Int
        var notes: String
        var isReminderOn: Bool
        var pickedDate: Date
        // Optional fields drive sheet/alert presentation:
        var errorMessage: String?
        var selectedEntry: ExampleEntry?
    }

    enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case save
        // ...
    }

    var body: some ReducerOf<Self> {
        BindingReducer()              // ← required for binding writes to mutate state

        Reduce { state, action in
            switch action {
            case .binding:
                return .none           // ← binding mutations already applied; usually no-op

            case .save:
                // ...
            }
        }
    }
}

struct ExampleView: View {

    @Bindable var store: StoreOf<ExampleFeature>

    var body: some View {
        Form {
            TextField("Notes", text: $store.notes)
            Toggle("Reminder", isOn: $store.isReminderOn)
            DatePicker("When", selection: $store.pickedDate)
        }
    }
}
```

Setting `$store.notes = "x"` from SwiftUI fires `.binding(.set(\.notes, "x"))`. `BindingReducer()` applies it to `state.notes`. No round-trip `case notesChanged(String)` action needed.

### 6.2 Optional state for sheets — pass `$store.<optional>` to `.sheet(item:)`

`@ObservableState var item: T?` plus `@Bindable var store` makes the optional binding presentation-ready. **Do not** wrap it in a manual `Binding(get:set:)` to convert to a Bool.

```swift
.sheet(item: $store.selectedSpecies) { species in
    SpeciesDetailScreen(species: species)
}
```

When the user dismisses the sheet, SwiftUI sets the binding to `nil` → fires `.binding(.set(\.selectedSpecies, nil))` → `BindingReducer()` applies → `state.selectedSpecies = nil`. No `.dismissed` action, no manual closure plumbing.

### 6.3 Alerts — embed the `ErrorAlert` reducer from `SharedUI`

For modal alerts (anything driven by a failure path), do **not** model the error as `var errorMessage: String?` and bridge it to `Binding<Bool>` via a hand-rolled `isPresent()` extension. That pattern relocates the manual `Binding(get:set:)` instead of removing it, and it doesn't compose.

Instead, embed the reusable [`ErrorAlert`](../Sources/SharedUI/ErrorAlert.swift) reducer from `SharedUI`. It owns its own `@Presents var alert: AlertState<...>?` and exposes a single `.show(title:message:)` action — failure paths just send to it.

**State + Action wiring:**

```swift
import SharedUI

@Reducer
struct ExampleFeature {

    @ObservableState
    struct State: Hashable {
        // ... feature fields ...
        var errorAlert = ErrorAlert.State()
    }

    enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case save
        case saveComplete(Result<ExampleEntry, Error>)
        case errorAlert(ErrorAlert.Action)
        case delegate(Delegate)
    }

    var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(\.errorAlert, action: \.errorAlert) { ErrorAlert() }

        Reduce { state, action in
            switch action {
            case .saveComplete(.failure(let error)):
                state.isLoading = false
                return .send(.errorAlert(.show(
                    title: String(localized: "Example.Error.Title", bundle: .module),
                    message: error.localizedDescription
                )))

            case .errorAlert:
                return .none

            // ...
            }
        }
    }
}
```

**View wiring** — single line, no manual binding:

```swift
.alert($store.scope(\.errorAlert.alert, action: \.errorAlert.alert))
```

`ErrorAlert` itself owns the OK button copy (localized in `SharedUI`'s `Localizable.xcstrings` as `Common.Alert.OK`), the `@Presents` plumbing, and the `.alert(.dismiss)` / `.alert(.presented(.ok))` paths that nil-out the alert state. Features just send `.errorAlert(.show(...))` and forget.

**Confirmation- and delete-style alerts** follow the same pattern — when those primitives ship in `SharedUI` (mirroring [PhotoCRM's `ConfirmationAlert` / `DeleteAlert`](../../RJTech.iOS.PhotoCRM/App/Sources/Common/Alert/)), embed them the same way. Don't roll one-off `Binding(get:set:)` per feature.

### 6.4 Observing specific bindings in the reducer

When the reducer needs to react to a specific binding write — for example, validating a text field as the user types — pattern-match the keypath:

```swift
Reduce { state, action in
    switch action {
    case .binding(\.title):
        // user mutated `title` — re-validate
        if state.title.nonEmptyOrWhitespace != nil {
            state.isTitleValid = true
        }
        return .none

    case .binding:
        return .none

    case .save:
        // ...
    }
}
```

`case .binding(\.title)` matches only when the binding action targets the `title` keypath. Other binding writes fall through to the catch-all `case .binding`. This keeps validation logic in the reducer rather than scattered across the view.

### 6.5 Anti-patterns

- ❌ **Manual `Binding(get: { store.foo }, set: { ... store.send(.fooChanged($0)) })`.** Use `$store.foo` plus `BindingReducer()`. The manual form bypasses the binding pipeline, makes tests asymmetric, and breaks under `@ObservableState`.
- ❌ **Custom `case fooDismissed` action whose only job is `state.foo = nil`.** Drop the action; `BindingReducer()` already handles nil-out via `.binding(.set(\.foo, nil))`. The custom action is redundant noise.
- ❌ **Hand-rolled `Binding<Wrapped?>.isPresent()` extension** to bridge optional state to a Bool binding for `.alert(isPresented:)`. Use the [`ErrorAlert`](../Sources/SharedUI/ErrorAlert.swift) reducer from `SharedUI` (§6.3) — it owns the binding plumbing once, in one place, and composes via `Scope` + `.alert($store.scope(...))`. The extension just relocates the manual `Binding(get:set:)` rather than removing it.
- ❌ **Forgetting `BindingReducer()` in `body`.** Without it, binding writes never reach state — bindings appear "frozen" at runtime. `BindingReducer()` must be the first reducer in the body composition so binding mutations apply before custom logic runs.
- ❌ **Using `@Bindable` without `BindableAction` on the action enum.** The `$store.foo` projection is unavailable; the compiler will error. Conform `Action` to `BindableAction` and add `case binding(BindingAction<State>)`.

### 6.6 Testing bindings and embedded alerts

Test binding mutations exhaustively, same as any other action — using `.binding(.set(\.<keypath>, value))`:

```swift
await store.send(.binding(.set(\.title, "Hello"))) {
    $0.title = "Hello"
    $0.isTitleValid = true        // include any side effects of `.binding(\.title)` keypath observers
}

// Sheet dismissal driven by setting `selectedSpecies` to nil:
await store.send(.binding(.set(\.selectedSpecies, nil))) {
    $0.selectedSpecies = nil
}
```

Don't introduce a `.dismissed` action just to make the test "look clean." The binding-set form is the canonical assertion and matches what SwiftUI actually fires at runtime.

**For embedded `ErrorAlert`**, assert both the `.show` action and the resulting `AlertState`:

```swift
await store.receive(\.saveComplete.failure) {
    $0.isLoading = false
}
await store.receive(\.errorAlert.show) {
    $0.errorAlert.alert = AlertState {
        TextState(ExampleFeature.errorTitle)
    } actions: {
        ButtonState(role: .cancel, action: .ok) {
            TextState(ErrorAlert.okTitle)
        }
    } message: {
        TextState(error.localizedDescription)
    }
}

// OK on the alert dismisses it:
await store.send(.errorAlert(.alert(.presented(.ok)))) {
    $0.errorAlert.alert = nil
}
```

`ErrorAlert.okTitle` is `public` on the reducer — tests reach it without `@testable import`. Use `expectedErrorAlert(title:message:)` from the **`AppTesting`** package target (see §16) to construct the matching `AlertState` — don't redefine it per-feature.

### 6.7 Buttons: use `Button(role:)` for system-semantic actions

> When a button has a system-recognized role (close, cancel, destructive), use the role-based `Button` initializer. The system supplies the glyph, the styling, and a localized accessibility label automatically. **Never** hand-roll an `Image(systemName: "xmark")` button + `.accessibilityLabel(...)` for a close action that SwiftUI already knows how to render.

The pattern:

```swift
.toolbar {
    ToolbarItem(placement: .topBarTrailing) {
        Button(role: .close) {
            store.send(.closeTapped)
        }
    }
}
```

That's the entire close-button. SwiftUI renders the X glyph at the platform-correct size (subtly different on iPhone vs iPad) and supplies the localized "Close" accessibility label across every system locale.

**The close button always sits on the right, in `.topBarTrailing`, never in `.cancellationAction`**, which on iOS puts it on the left. Seven sheets used that slot while Feedback and the walk reminders put theirs on the right, so the same X changed corners from one sheet to the next; every sheet now closes from the same corner. A sheet with a second bar button puts that one on the left, as the walk-reminders sheet does with its +.

**The roles to know:**

| Role | When to use | What SwiftUI renders |
|---|---|---|
| `.close` | **Sheet root only.** Fires `closeTapped → delegate(.dismissed)` in the reducer. Pushed screens never need this — see the rule below. | X glyph + system "Close" accessibility label |
| `.cancel` | Explicit "Cancel" button in a confirmation dialog or alert. | "Cancel" text label, secondary styling |
| `.destructive` | Buttons whose action removes data. Pixfin has none in v1 (see [feedback_no_destructive_actions](feedback_no_destructive_actions.md)) — listed for completeness. | Red text, destructive prominence |

**Drop the manual `.accessibilityLabel(...)` override and its xcstrings key.** The role's system label is already localized; piling a custom `<Feature>.CTA.Close` key on top is redundant work and an extra string to maintain. Use a custom label only when the button's role differs from its visible meaning (rare).

**Pushed screens never get a close button.** When a feature is presented by being pushed onto a parent's `NavigationStack` (via `Path` element or `.navigationDestination(item:)`), `NavigationStack` already supplies a system back chevron in the leading toolbar position — that *is* the dismissal affordance. Adding `Button(role: .close)` to a pushed screen creates two competing exits in the same toolbar (the system chevron + the X), which looks broken. If a screen is presented in **both** sheet and push contexts, design the screen *without* the close button and let the sheet caller wrap it: `.sheet(item:) { childStore in NavigationStack { FeatureView(store: childStore) } }` so the sheet root inherits the same back-chevron-only affordance. Single source of truth for dismissal at the screen's root step.

This also means a feature presented exclusively via push doesn't need a `closeTapped` action or a `.delegate(.dismissed)` case at all — system back clears the binding (`@Presents` optional → nil, or `StackState` element popped), which TCA's `.ifLet` / `.forEach` cleans up automatically with no reducer round-trip. Don't keep `closeTapped` as dead code "for future use"; remove it and re-add when a real close button comes back.

**When NOT to use `Button(role:)`:**

- Pushed screens (per the rule above) — system back chevron is the close affordance.
- Primary CTAs (e.g., "Subscribe", "Continue", "Start tank") — these are app-specific, not system-semantic. Use the standard `Button { ... } label: { Text("Feature.CTA.Continue", bundle: .module) }` form.
- Buttons with custom artwork (sprites, gradient backgrounds) — `Button { ... } label: { ... }` so you control the label.
- Toolbar items that hand-pick a system symbol (e.g. `share`, `info.circle`) — those don't have a `ButtonRole`, so use the standard form.

**Testing.** Role-based buttons fire the same action as any other button — there's nothing role-specific to assert in `TestStore` tests. Reducer tests assert `closeTapped → delegate(.dismissed)` exactly as before. Snapshot tests pick up the new glyph automatically; refresh reference images on first run after switching to `Button(role:)`.

**Migration heuristic.** Anywhere code reads:

```swift
Button {
    store.send(.closeTapped)
} label: {
    Image(systemName: "xmark")
        .font(.body.weight(.semibold))
}
.accessibilityLabel(Text("<Feature>.CTA.Close", bundle: .module))
```

…replace with `Button(role: .close) { store.send(.closeTapped) }` and delete the `<Feature>.CTA.Close` xcstrings entry.

### 6.8 Reduce Motion

> **Any feature with motion or animation must honor `accessibilityReduceMotion`.** Observe it once in the view, thread it through `State`, and gate motion in the render layer from state — never read `UIAccessibility` / `UITraitCollection` / the environment from inside a reducer or an SKScene.

The flow mirrors every other external input — one-way and testable:

```swift
// View: observe the environment, forward it into the reducer.
@Environment(\.accessibilityReduceMotion) private var reduceMotion
// ...
.onChange(of: reduceMotion, initial: true) { _, new in
    store.send(.reduceMotionChanged(new))
}
```

```swift
// Feature: store it on State; push it into children via reduce(...),
// the same as any other input — children never read the environment.
case let .reduceMotionChanged(value):
    state.reduceMotion = value
    return .none
```

The render layer (SpriteKit scene, SwiftUI animation) reads `state.reduceMotion` and gates motion from it. The reference path is `TankView` → `TankFeature` → `CreatureSimulationFeature` → `TankScene`: the view observes the trait, the parent pushes it into the simulation child via `reduce(...)`, and the scene reads `state.reduceMotion` to suppress the step-driven parallax while the reducer-owned targets stay deterministic.

**What to suppress vs. keep.** Reduce Motion targets *vection* — motion that simulates self-movement or can trigger vestibular discomfort, not animation in general:

- **Suppress:** large translational moves, full-field or coherent-direction parallax / optical flow, big scale / slide / spring transitions — anything that reads as "the world is moving past you."
- **Keep:** small, incoherent, ambient motion (subtle fades, gentle independent particles, a slow idle wiggle). The test is "could this read as self-motion," not "does this move at all."

**Always preserve an equivalent non-motion representation of the same information.** If a motion conveys state or progress, suppressing it under Reduce Motion must not leave those users with *less information* — the same signal has to remain through a non-motion channel (a color / gradient / opacity shift, a bar, a label, a count). Example: the journey-progress cue is a coherent particle flow (suppressed under RM), but the keyframe-driven backdrop hue/gradient still advances with progress and the steps bar is unchanged, so RM users still perceive progress — just without the optical flow.

**Testing.** Because `reduceMotion` lives on `State`, reducer tests assert the RM path deterministically (e.g. derived motion targets are identical / clamped when `reduceMotion: true`) — do this for any feature whose state derives motion. When the motion is purely render-side (an SKScene transform with no reducer-observable effect) there is no unit/snapshot surface: say so explicitly in the change and verify manually with Reduce Motion toggled both ways (Settings → Accessibility → Motion → Reduce Motion, or Xcode's Environment Overrides). A store-less SwiftUI view that animates takes `reduceMotion` as a plain value from the view that observes it, never from the environment: the key is read-only, so a value passed in is the only way a snapshot suite can hold the motion still.

**Anti-patterns:**

- ❌ Reading `UIAccessibility.isReduceMotionEnabled` / `traitCollection` inside a reducer or SKScene. Thread it through `State` so it stays one-way and testable.
- ❌ Suppressing a motion cue under Reduce Motion and leaving nothing in its place — that's an information regression, not an accessibility win.
- ❌ Treating Reduce Motion as "disable all animation." Gentle ambient / idle motion is fine; only vection-inducing motion is in scope.

### 6.9 VoiceOver / accessibility

> **Every screen must read correctly under VoiceOver.** VoiceOver behaviour is determined almost entirely by the view code, so it's a per-feature authoring concern — like Reduce Motion (§6.8). The product baseline is in Features §3.11; this is the *how*.

**The rules (every feature):**

- **Hide decorative imagery.** A purely visual `Image(systemName:)` or piece of artwork carries nothing VoiceOver should read — mark it `.accessibilityHidden(true)`. (The animated SpriteKit scene is opaque to VoiceOver anyway; surface its *state* through the SwiftUI controls overlaying it, not the scene.)
- **Every actionable control stays labeled — including transient states.** A native `Button` / `Toggle` with a `Text` label announces itself correctly. **Watch dynamic labels:** a button that swaps its label for a spinner while loading (`if isLoading { ProgressView() } else { Text(…) }`) goes *nameless* in that state — pin a stable name with `.accessibilityLabel(Text("…", bundle: .module))` on the **Button** (outside the label closure) so it stays announced through every state. The `.disabled` trait already conveys "busy."
- **Selectable cells convey selection as a *trait*, not a glyph.** A picker row (theme / journey / species) marks the selected item with a visual indicator (filled circle, checkmark) — that glyph is decorative, so hide it (`.accessibilityHidden(true)`) and announce the state on the row's control with `.accessibilityAddTraits(isSelected ? .isSelected : [])`. VoiceOver then says "…, selected" instead of reading the indicator aloud as "circle." (Same for a lock glyph on a premium-gated row — hide the icon; the row's *text* carries the "Premium" meaning.)
- **Screen titles are headers.** Add `.accessibilityAddTraits(.isHeader)` to each screen's title `Text` so VoiceOver users can jump to it via the heading rotor and perceive structure.
- **Move focus when content swaps in place.** When navigation changes the screen *without* a push/pop (a paged `TabView`, an in-place step flow), VoiceOver focus is left behind on the old position. Drive it with `@AccessibilityFocusState` on the container, thread the projected binding into each screen, bind each title with `.accessibilityFocused(_:equals:)`, and move it on the state change:

```swift
@AccessibilityFocusState private var focusedStep: Step?

TabView(selection: $store.step) {
    // each screen's title: .accessibilityFocused($focusedStep, equals: <that step>)
}
.onChange(of: store.step) { _, newStep in focusedStep = newStep }   // announce the new screen
```

- **Reading order follows layout** (top-to-bottom, leading-to-trailing) — keep title before subtitle. Only reach for `.accessibilityElement(children: .combine)` when two texts genuinely read as one phrase; usually leave them separate so users can skip.

**Testing.** Accessibility modifiers are **view-only** — they render nothing, so snapshot baselines and reducer behaviour are unchanged and they need **no Swift test** (flag it explicitly, as with §13.5 identifiers). They're also invisible to the XCUITest suite, which runs with VoiceOver **off**. So VoiceOver is verified manually: the **Accessibility Inspector** (Xcode → Open Developer Tool) audits labels / traits / contrast / hit-targets against the booted sim, and **focus movement needs VoiceOver actually on** (no headless tool drives VoiceOver focus). Call it out as a manual-verify in the change, the same way render-side Reduce Motion is (§6.8).

---

## 7. The `*NavigationStackFeature` pattern

### 7.1 Sheets for one-shots, push for linear multi-step flows

> **Multi-step *linear* flows belong on a `NavigationStack`, not stacked sheets.** A sequential progression where each step advances toward a single end goal (theme → species → naming → confirm; list → detail → edit) wants the system back chevron at every level, slide transitions, and a stable "I'm N steps deep" mental model. Don't fake that with modals on top of modals — push the whole flow onto a parent stack.

**Sheets compose fine when each layer is a leaf.** Sheet-from-sheet is *not* universally banned — it's the natural shape when the inner sheet is a one-shot configuration / secondary screen related to the outer sheet, not a step in a linear progression. Example: a sheet that manages a list presents a second sheet that configures how that list behaves. Both are self-contained, both dismiss with swipe-down, the relationship is "configure an aspect of the parent" rather than "step N of N." iOS handles this correctly and Apple's own apps do it routinely.

**A leaf reachable from two parents is presented by each of them, never routed through the other.** Each parent seats it directly rather than opening the other parent and pushing the leaf on top - that would put a screen the user never asked for underneath the one they did. `PaywallFeature`, seated by every feature that gates something, is the standing example. Two consequences follow, and both are the delegate rule (§5) doing its job: the child emits `.delegate(.dismissed)` and knows nothing about which parent seated it, and **each parent owes the swipe-down's analytics separately** - a swipe is absorbed by whichever `.ifLet` holds the presentation and never reaches the child's reducer, so the shared `dismissedCommand(state:)` helper is `public` and every parent calls it. A second parent that seats a leaf and forgets that half leaves its visits with no recorded outcome.

**Use push when:**

- The flow has clear sequential steps the user advances through (theme → species → naming → confirm).
- Each step needs its own back-button-to-previous-step navigation.
- The list-detail pattern applies (the `*NavigationStackFeature` triple in §7.2).
- A reused feature needs to land in a stack from one parent and a sheet from another — design it push-only and let the sheet caller wrap: `.sheet(item:) { NavigationStack { FeatureView(store:) } }`.

**Use a sheet (or sheet-from-sheet) when:**

- The presented screen is a leaf — a one-shot the user finishes and dismisses.
- The relationship is "configure / look at / do this thing once," not "step N of N."
- The screen is unrelated to the surrounding flow (a paywall presented over any context, an onboarding replay).

**Don't:**

- Stack sheets to fake a linear flow. If you find yourself presenting sheet → sheet → sheet for theme → species → naming, that's the anti-pattern this section exists to prevent — push the flow instead.
- Present a *push that escapes the sheet's `NavigationStack`*. Inner pushes inside a sheet's own `NavigationStack` are the right tool; pushes that punch out to a parent stack from inside a sheet are confusing for both the framework and the user.
- **Show two back buttons in the toolbar.** When a multi-step flow lives inside a *single* pushed destination with internal step state (the way `ThemePickerFeature` switches between theme / species / naming inside one Path element), the parent `NavigationStack` is still drawing its system back chevron — and any custom step-back button you add in `.navigation` placement renders *next to* it, not in place of it. The user sees two `<` glyphs side by side: the system one pops the whole flow, yours steps inward by one substep. Fix it by hiding the system chevron at non-root substeps so only the inner step-back is visible:

  ```swift
  .navigationBarBackButtonHidden(store.step != .root)   // .theme in our case
  .toolbar {
      if store.step != .root {
          ToolbarItem(placement: .navigation) {
              Button { store.send(.backTapped) } label: {
                  Image(systemName: "chevron.left")
              }
          }
      }
  }
  ```

  At the root substep the system back chevron pops the entire pushed destination off the parent stack (the user's "abandon the flow" affordance). At deeper substeps the custom button steps the inner state back by one. Same back-glyph affordance, never two of them.

**Delegate consequence:**

- **Sheet-presented features** emit `.dismissed` (close button → `.delegate(.dismissed)` → parent clears the optional).
- **Push-presented features** don't emit `.dismissed` — system back chevron clears the binding (`@Presents` optional → nil, or `StackState` element popped) directly via `.ifLet` / `.forEach`. No `closeTapped` action, no `.dismissed` delegate case (per §6.7).

### 7.2 List-detail flow: the `*NavigationStackFeature` triple

A list-detail flow always lives in three features:
- `<Name>ListFeature` — the root screen of the stack (e.g. `GalleryListFeature`)
- `<Name>Feature` — a detail or editor screen pushed onto the stack (e.g. `GalleryEntryFeature`)
- `<Name>ListNavigationStackFeature` — owns the `StackState` + `Path` enum, scopes to the root feature, and is the **only** place that intercepts delegate actions from pushed children

```swift
@Reducer
struct GalleryListNavigationStackFeature {

    @Reducer
    enum Path {
        case entryDetails(GalleryEntryFeature)
        case filteredEntries(FilteredEntriesFeature)
        case themePicker(ThemePickerFeature)
    }

    @ObservableState
    struct State: Hashable {
        var path = StackState<Path.State>()
        var gallery = GalleryListFeature.State()
    }

    enum Action {
        case path(StackAction<Path.State, Path.Action>)
        case gallery(GalleryListFeature.Action)
    }

    var body: some ReducerOf<Self> {
        Scope(\.gallery, action: \.gallery, GalleryListFeature.init)
        Reduce { state, action in
            switch action {

            // Theme picker pushed deep in the stack selected → pop, push value into previous screen
            case .path(.element(let id, action: .themePicker(.delegate(.selected(let theme))))):
                state.path.pop(from: id)
                guard let lastId = state.path.ids.last else { return .none }
                state.path[id: lastId, case: \.entryDetails]?.reduce(theme: theme)
                return .none

            case .path(.element(let id, action: .themePicker(.delegate(.cleared)))):
                state.path.pop(from: id)
                guard let lastId = state.path.ids.last else { return .none }
                state.path[id: lastId, case: \.entryDetails]?.reduce(theme: nil)
                return .none

            // Detail screen deleted → pop + refresh root list
            case .path(.element(let id, action: .entryDetails(.delegate(.deleted)))):
                state.path.pop(from: id)
                return state.gallery.fetch().map(Action.gallery)

            // Detail screen edited a stat → refresh root list (no pop)
            case .path(.element(_, action: .entryDetails(.delegate(.statsUpdated)))):
                return state.gallery.fetch().map(Action.gallery)

            default:
                return .none
            }
        }
        .forEach(\.path, action: \.path)
    }
}

extension GalleryListNavigationStackFeature.Path.State: Hashable {}
```

**Five rules for navigation-stack features:**

1. **`Path` is a `@Reducer enum`.** Each case is `case <name>(<Feature>)`. The compiler synthesises `Path.State` and `Path.Action`.
2. **State holds `var path = StackState<Path.State>()` plus the root feature's state.** Both are unmarked (`internal`) — the SwiftUI `NavigationStack(path:)` binding needs them, as does the navigation reducer that intercepts delegate edges.
3. **Three kinds of delegate handlers, in order:**
   - **Pop + apply value:** child saved/deleted, parent pops it and pushes the value into the previous screen via that screen's `mutating reduce(...)`.
   - **Pop + refresh root:** terminal action (e.g. `deleted`) that invalidates the list — pop and call `state.sessions.fetch()`.
   - **No-pop + refresh root:** child stayed visible but root's data changed (e.g. `paidUpdated` from inside detail) — just call `fetch()`.
4. **Do not put business logic in the navigation feature.** Its only job is wiring delegate edges. If the body grows beyond ~50 lines of switch cases, you're solving the wrong problem in the wrong place.
5. **The NavigationView wrapper is a sibling struct in the same file**, not buried elsewhere:

```swift
struct GalleryListNavigationStack: View {

    @Bindable var store: StoreOf<GalleryListNavigationStackFeature>

    var body: some View {
        NavigationStack(path: $store.scope(\.path, action: \.path)) {
            GalleryListView(store: store.scope(\.gallery, action: \.gallery))
        } destination: { store in
            switch store.case {
            case .entryDetails(let store): GalleryEntryView(store: store)
            case .filteredEntries(let store): FilteredEntriesView(store: store)
            case .themePicker(let store): ThemePickerView(store: store)
            }
        }
    }
}
```

**Cross-tab coordination** lives one level up, in `AppFeature`. For example: when a tank is completed inside the Home tab and that completion needs to invalidate the Gallery tab's stats:

```swift
// In AppFeature.body
case .tank(.path(.element(_, action: .tankDetails(.delegate(.completed))))):
    state.gallery.path = .init()
    return state.gallery.gallery.fetch().map { .gallery(.gallery($0)) }
```

`AppFeature` reaches into its child navigation features the same way: clear the path, then call the root feature's `fetch()` mutating-reduce-style helper.

### 7.3 Linear multi-step flows: one feature per step

> **Each substep of a linear push flow is its own feature, pushed as its own `Path` element. Don't build a single feature with internal `step:` state and try to swap content per substep.**

The new-tank flow on the Home tab is the canonical example — three pushed destinations, not one:

```swift
@Reducer
public enum Path {
    case themePicker(ThemePickerFeature)        // step 1: pick theme
    case speciesPicker(SpeciesPickerFeature)    // step 2: pick species (init takes theme)
    case creatureNaming(CreatureNamingFeature)  // step 3: name creature (init takes theme + species)
}
```

**Why per-step features, not a single feature with `step` state:**

- `NavigationStack` provides the system back chevron at the boundary between path elements, not between substeps inside a single destination. A single destination with internal `step` state has *one* system back chevron per push — popping the whole destination — for every substep. To navigate intra-step you'd add a custom `chevron.left` toolbar item, which renders *next to* the system one and produces the "two back buttons" anti-pattern from §7.1.
- Per-step features mean per-step pushes. System back at species pops to theme; at naming pops to species; at theme pops the entire flow off the parent stack. No custom back UI required, no `.navigationBarBackButtonHidden`, no `backTapped` action.
- State stays focused. ThemePicker has `selectedTheme` only. SpeciesPicker has `theme: SpeciesTheme` (let, passed in) plus its own `availableSpecies` / `selectedSpecies`. CreatureNaming has `theme` + `species` (both `let`) + `creatureName`. Nothing leaks between steps; no `if step == .X` branches anywhere.

**State threading — encode the precondition in the type.** Each downstream step's `init` takes the upstream selections as `let` parameters. The species picker can't exist without a theme; the naming step can't exist without a theme + species:

```swift
public struct State: Hashable {
    public let theme: SpeciesTheme
    public let species: Species
    var creatureName: String
    public init(theme: SpeciesTheme, species: Species) { ... }
}
```

No optionals to guard against, no "what if the theme isn't set" code paths.

**Delegate threading — carry the upstream context forward** so the navigation feature doesn't walk the path back to find values from earlier steps:

```swift
// SpeciesPickerFeature.Delegate
case speciesSelected(theme: SpeciesTheme, species: Species)
```

The navigation reducer reads the delegate and pushes the next step with both values in hand:

```swift
case let .path(.element(_, action: .speciesPicker(.delegate(.speciesSelected(theme, species))))):
    state.path.append(.creatureNaming(CreatureNamingFeature.State(theme: theme, species: species)))
    return .none
```

**Terminal step → collapse the entire flow.** The last step's confirm delegate carries a fully-formed result tuple. The navigation feature clears the whole path and forwards the result to the root feature via a public effect-returning helper:

```swift
case let .path(.element(_, action: .creatureNaming(.delegate(.confirmed(theme, species, name))))):
    state.path = StackState()                                          // collapse the entire flow
    return state.tank
        .confirmNewTank(theme: theme, species: species, name: name)    // → Effect<TankFeature.Action>
        .map(Action.tank)
```

(`state.path = StackState()` is the canonical "pop everything"; `state.path.removeAll()` works equivalently. Either collapses N elements at once — don't iterate `pop(from:)` per element.)

**Branch handlers pop just the triggering element.** When a step's delegate signals an exit branch - abandon-and-return, say - pop that one element and call a `mutating` helper on the root feature:

```swift
case .path(.element(let id, action: .example(.delegate(.abandoned)))):
    state.path.pop(from: id)
    state.example.resetDraft()
    return .none
```

**Re-popping a step destroys its state.** When the user backs from species → theme and re-pushes species, a *new* `SpeciesPickerFeature.State(theme:)` is constructed and the previous selection is gone. That's intentional: species selection only makes sense relative to the chosen theme, so a theme change should reset the species pick. If you find yourself wanting to preserve cross-pop state, the flow probably wants different shape.

---

## 8. The `RootFeature` pattern (gating, not tabs)

Above `AppFeature` sits a `RootFeature` whose only job is to decide which screen the app is showing right now — `onboarding` or `app`. There is no login screen because Pixfin has no auth (per Features §7).

State is a **struct holding a `@Shared` gate flag plus a `screen: Screen` case-pathable enum**. The flag (`hasSeenOnboarding`) lives in `State` rather than at the reducer level so the persistence-derived value stays in the place TCA's tools (`TestStore`, observation, snapshots) already track. The screen enum holds the live child state for whichever flow is mounted.

```swift
@Reducer
public struct RootFeature {

    public init() {}

    @ObservableState
    public struct State: Hashable {

        @Shared(.appStorage("hasSeenOnboarding")) public var hasSeenOnboarding: Bool = false
        public var screen: Screen

        @CasePathable
        public enum Screen: Hashable {
            case onboarding(OnboardingFeature.State)
            case app(AppFeature.State)
        }

        public init() {
            self.screen = hasSeenOnboarding ? .app(.init()) : .onboarding(.init())
        }
    }

    public enum Action {
        case onboarding(OnboardingFeature.Action)
        case app(AppFeature.Action)
    }

    public var body: some Reducer<State, Action> {
        Reduce { state, action in
            switch action {
            case .onboarding(.delegate(.completed)):
                state.$hasSeenOnboarding.withLock { $0 = true }
                state.screen = .app(.init())
                return .none

            default:
                return .none
            }
        }
        .ifCaseLet(\.screen.onboarding, action: \.onboarding) {
            OnboardingFeature()
        }
        .ifCaseLet(\.screen.app, action: \.app) {
            AppFeature()
        }
    }
}
```

**Why struct-with-screen-enum, not state-as-enum directly:**

- **`@Shared` slices live in state.** The persistence flag belongs in `State` alongside any other persisted-yet-observed value (per Stack §2.3). A state-as-enum can't carry a `@Shared` property without per-case duplication; struct-with-screen-enum carries the flag once.
- **No `loading` case needed.** `@Shared(.appStorage(...))` reads synchronously from `UserDefaults`, so `State.init()` can compute the initial screen on the spot. No `.checkOnboarding` bootstrap action, no flicker, no first-frame loading view.
- **Restoration is deterministic.** The flag's value at `State.init()` time picks the screen. A `TestStore` constructed from `State()` gets the same routing the live app would for that flag value.

**Mechanics worth pinning:**

- **`Screen` is `@CasePathable`** — gives `.ifCaseLet(\.screen.<case>, ...)` and `store.scope(\.screen.<case>, ...)` chained through the struct's `screen` property.
- **`@Shared` mutation goes through `state.$flag.withLock { ... }`** — same `withLock` discipline as a reducer-level `@Shared`, just prefixed with `state.` because the projected value is on `State`, not the reducer.
- **`State.init()` reads `hasSeenOnboarding` directly** — Swift initializes the property wrapper from the declaration's default (`= false`) before `init()` runs, so the wrapped value is readable. No need for an explicit `_hasSeenOnboarding = Shared(...)` unless a parent needs to inject the `Shared` (not needed for this app).

`RootFeature` decides `onboarding (if !hasSeenOnboarding) → app`. Onboarding completion flips the flag and swaps the screen in one reducer step. `AppFeature` owns the 4-tab `TabView` (or `NavigationSplitView` on iPad) per Features §3.0.

**`RootFeature` also has a `case launch`**, dispatched by the app delegate at process start (§9). It starts the StoreKit entitlement reconcile itself, on every launch including one that opens onto onboarding, and forwards to `AppFeature.onLoad` *only when the app screen is mounted*, so the rest of launch-time coordination (HealthKit observer arming, watch/cloud sync) runs on every launch without depending on a view, including a launch that connects no scene at all. The reconcile is the one piece that cannot wait for the app screen: the tour ends by offering the guided paywall, and that offer needs StoreKit's answer (Features §3.10). It reports back as `.entitlementReconciled`, forwarded to `AppFeature` once the app screen is up and dropped during onboarding, where the answer is simply left in the slice for the handover to read. **A background relaunch is not UI-less, though**: it usually does connect the scene and load the views, with nobody looking, so nothing in the cascade - and no view hook - may assume the user is there. `AppFeature` waits for the scene's first activation before anything that does (the What's New auto-present, widget adoption; Features §3.22, Stack §7). `AppFeature.onLoad` is **idempotent** — guarded by a `didRunLaunch` flag — so the delegate's `.launch` and the app screen's view `.onLoad` (fired whenever that view loads, post-onboarding included) collapse to a single run. Onboarding completion itself just swaps the screen and returns `.none`; the freshly-mounted app view's `.onLoad` arms coordination from there.

> `hasSeenOnboarding` is `.appStorage` (default `false`) in **both** configurations: onboarding shows once on a clean install, then is skipped on every later launch. There is no DEBUG skip-onboarding shortcut — see §8.1 for the dev-state persistence convention.

### 8.1 Dev-state convention: local in DEBUG, CloudKit in RELEASE

**Every persisted `@Shared` slice is `#if DEBUG → local` / `#else → CloudKit-mirrored (or local)`.** Both branches *persist* — a dev build survives relaunch — but DEBUG stays purely on-device while RELEASE adds a CloudKit mirror to the irreplaceable slices. This covers the `SharedKeys.swift` keys (`currentTank`, `galleryRecords`, `daysActive`, `currentLifetimeSteps`, `lifetimeTanksStarted`, `planStartedOn`, `soundEnabled`, `iapEntitlements`) and `RootFeature`'s inline `hasSeenOnboarding`.

The key-type constraint differs between strategies (`FileStorageKey` / `CloudKitMirroredFileStorageKey` / `AppStorageKey`), so the branch is compile-time:

```swift
#if DEBUG
extension SharedReaderKey where Self == FileStorageKey<Tank?>.Default {
    /// DEBUG — local App Group file (`.dev` container); never the network.
    public static var currentTank: Self {
        Self[.fileStorage(AppGroup.containerURL.appending(path: "currentTank.json")), default: nil]
    }
}
#else
extension SharedReaderKey where Self == CloudKitMirroredFileStorageKey<Tank?>.Default {
    /// RELEASE — local file PLUS a mirror to the user's private CloudKit DB.
    public static var currentTank: Self {
        Self[
            .cloudKitMirroredFileStorage(
                AppGroup.containerURL.appending(path: "currentTank.json"),
                recordName: "currentTank"
            ),
            default: nil
        ]
    }
}
#endif
```

**DEBUG persists, on-device only.** Dev builds survive relaunch (file / appStorage in the `.dev` App Group container) but never round-trip through a real iCloud account: `cloudSyncService`'s DEBUG `liveValue` is a `Noop`, and the launch restore (`CloudSyncFeature`) short-circuits at the account check. RELEASE is the only configuration that touches CloudKit (Stack §5.2).

**The one exception — `galleryRecords` is `.inMemory` in DEBUG, seeded at launch.** It resets each launch and `AppLaunch.bootstrap()` seeds it with the 14-creature dev roster (`MockGalleryRepository.seed`), so the gallery always opens onto a full set of sprites; completed tanks show in-session but don't survive relaunch. (RELEASE `galleryRecords` is CloudKit-mirrored like the others.)

**Invariant — strategy swap only.** Key identifiers and persisted data shapes are identical across branches (Stack §5.2.3), so reducers, views, call sites, and tests are untouched. `@Shared(.currentTank)` resolves to whichever `SharedReaderKey` extension the active build configuration compiled.

**Onboarding shows once.** `hasSeenOnboarding` is `.appStorage` (default `false`) in both configs — onboarding appears on a clean install, then is skipped on every later launch. There is no DEBUG inMemory-skip; `RootFeature.State.init()` reads the persisted flag the same way in both configurations.

**`lifetimeTanksStarted` is file-backed** (DEBUG `.fileStorage`, RELEASE `.cloudKitMirroredFileStorage`), not appStorage, so it reuses the same custom key as the other mirrored slices and its difficulty-ramp ordinal survives reinstall.

---

## 9. The `EntryPoint.swift` boundary

Each Apple-required Xcode target holds exactly one file with the `@main` attribute and nothing else. There are four: `App/EntryPoint.swift` (iOS app) and `Widget/EntryPoint.swift` (widget) keep that name; the two watch targets keep Xcode's template-generated names — `Watch/PixfinWatchApp.swift` (watch app) and `WatchWidget/PixfinWatchWidgetBundle.swift` (watch complication extension) — but follow the same thin-boundary rule: build the root store and mount a view from a package product, nothing more. The iOS app target's looks like:

```swift
import ComposableArchitecture
import Root
import SwiftUI

class AppDelegate: NSObject, UIApplicationDelegate {
    // The root store is created here (after bootstrap), not inside the
    // WindowGroup, so it exists on every process launch without waiting on a
    // view. A background relaunch usually builds the window content anyway,
    // with nobody looking, but a launch that connects no scene never runs that
    // closure. `.launch` then arms launch-time coordination (HealthKit
    // observer, watch/cloud sync, entitlement reconcile) so a background step
    // delivery can complete a tank + push.
    var store: StoreOf<RootFeature>?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: ...) -> Bool {
        AppLaunch.bootstrap()   // launch-time setup (crash reporting); the app target imports no SDKs
        let store = Store(initialState: RootFeature.State(), reducer: { RootFeature() })
        self.store = store
        store.send(.launch)
        return true
    }
}

@main
struct EntryPoint: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        WindowGroup {
            if let store = delegate.store {
                RootView(store: store)
            }
        }
    }
}
```

No `.preferredColorScheme(...)` — Pixfin honors system Appearance per Stack §3.4. The **app delegate** owns the global store: it's created in `didFinishLaunchingWithOptions` (after `bootstrap`, preserving the dependency-prep ordering) and sent a `.launch` action, then the `WindowGroup` just mounts `delegate.store`. This is deliberately *not* the usual `WindowGroup { RootView(store: .init(...)) }` shape — that closure runs only when a scene connects, and a background launch does not always connect one, so the store (and thus the HealthKit observer) would come up for some background relaunches of a terminated app and not others. When a scene does connect in the background, its views load with nobody looking; that is a separate problem, handled where "someone is looking" matters (§8, Features §3.22, Stack §11). Creating it in the delegate fixes that; `RootFeature.launch` forwards to `AppFeature.onLoad` (idempotent — see §8) to arm the launch cascade. SDK bootstrapping stays out of it: crash reporting (Sentry) is started from each app's entry point — `AppLaunch.bootstrap()` (iOS) and `WatchLaunch.bootstrap()` (watch), both forwarding to `CrashReporter` in package targets — and analytics (PostHog) initializes lazily inside the live `AnalyticsService` provider, so neither app target imports an SDK directly. Everything below it is declared in package targets. The watch app's `PixfinWatchApp.swift` is the same shape — its `init()` calls `WatchLaunch.bootstrap()`, then it mounts `WatchAppView` from the `WatchUI` product; the complication's `PixfinWatchWidgetBundle.swift` mounts the `Widget` from `WatchComplications`.

---

## 10. Dependencies — three layers, three names

Side effects are organised into three role-named layers. Each is a `@Dependency`-registered protocol. **Reducers never call `URLSession`, `HKHealthStore`, `Transaction.currentEntitlements`, etc. directly** — they always go through one of these.

| Layer | Suffix | Owns | Imports |
|---|---|---|---|
| **Repository** | `*Repository` | A single domain entity's CRUD: `entries(on:)`, `add(on:)`, `delete(id:)` | `Models` only |
| **Mapper** | `*Mapper` | Pure translation between layers: `Response → Domain`, `Domain → Request` | `Models` only |
| **Service** | `*Service` | Cross-cutting orchestration of platform APIs (StoreKit, HealthKit, CloudKit, notifications) | `Models`, plus the relevant Apple framework |

### 10.1 Repository

```swift
import Dependencies
import Foundation

// MARK: - Interface
protocol ExampleRepository: Sendable {
    func entries(on date: Date) async throws -> [ExampleEntry]
    func add(on date: Date) async throws -> ExampleEntry
    func delete(id: UUID) async throws
}

// MARK: - Implementation
final class ExampleRepositoryImpl: ExampleRepository, @unchecked Sendable {
    // ... in-memory or @Shared-backed storage
}

// MARK: - DependencyValues
extension DependencyValues {
    var exampleRepository: any ExampleRepository {
        get { self[ExampleRepositoryKey.self] }
        set { self[ExampleRepositoryKey.self] = newValue }
    }
    enum ExampleRepositoryKey: DependencyKey {
        static let liveValue: any ExampleRepository = ExampleRepositoryImpl()
    }
}
```

**Conventions:**
- One file per repository: `ExampleRepository.swift` contains the protocol, the impl, and the `DependencyValues` extension. Mock data lives in a same-file `extension ExampleRepositoryImpl { static var mockEntries: [...] }`.
- The `liveValue` constructs the impl directly (`ExampleRepositoryImpl()`) — `DependencyKey.liveValue` is itself resolved once, so the dependency is effectively a single instance without a hand-rolled accessor. Use `final class … @unchecked Sendable` while the backing store is an in-memory mock holding mutable state; flip to a `struct` once it is backed by `@Shared` / file storage / CloudKit.
- Methods take **plain Swift types** (`Date`, `Int`, `UUID`), never `Response`/`Request` types — those are mapper concerns.

### 10.2 Mapper

Translation between transport types and domain types is its own dependency, so reducers and repositories don't both depend on the shape of the wire format:

```swift
protocol ClientMapper: Sendable {
    func map(response: ClientResponse) -> Client
}

struct ClientMapperImpl: ClientMapper {
    func map(response: ClientResponse) -> Client { ... }
}

extension DependencyValues {
    var clientMapper: any ClientMapper {
        get { self[ClientMapperKey.self] }
        set { self[ClientMapperKey.self] = newValue }
    }
    enum ClientMapperKey: DependencyKey {
        static let liveValue: any ClientMapper = ClientMapperImpl()
    }
}
```

**When to introduce a mapper:**
- Network/CloudKit responses where the wire shape diverges from the domain model
- A bundled JSON catalog (e.g. a sprite-atlas manifest) whose on-disk shape diverges from its in-app domain model
- Skip it for trivial 1:1 mappings — premature mapping is just boilerplate

### 10.3 Service

Services wrap platform APIs that don't fit a CRUD shape:

```swift
protocol SubscriptionService: Sendable {
    func currentEntitlement() async -> Entitlement
    func refreshEntitlements() async throws -> Entitlement
    func purchase(plan: SubscriptionPlan) async throws -> Entitlement
    func restorePurchases() async throws -> Entitlement
}

// Real impl
struct StoreKitSubscriptionService: SubscriptionService { ... }

// Mock impl (used as liveValue during development)
struct MockSubscriptionService: SubscriptionService {
    // ...
}

extension DependencyValues {
    var subscriptionService: any SubscriptionService {
        get { self[SubscriptionServiceKey.self] }
        set { self[SubscriptionServiceKey.self] = newValue }
    }
    enum SubscriptionServiceKey: DependencyKey {
        static let liveValue: any SubscriptionService = MockSubscriptionService()
    }
}
```

**Pixfin services to expect** (per Stack §2.4):

| Service | Wraps |
|---|---|
| `HealthKitClient` | `HKHealthStore`, observer queries, background delivery |
| `NotificationsClient` | `UNUserNotificationCenter` |
| `StoreKitClient` / `SubscriptionService` | StoreKit 2 |
| `CloudSyncService` | CloudKit private DB |
| `HapticsClient` | `UINotificationFeedbackGenerator` |
| `AmbientAudioService` | `AVAudioEngine` + `AVAudioPlayerNode` — per-journey ambient loop (gapless, `.ambient` session) |
| `MailComposeService` | `MFMailComposeViewController` — presents the system mail composer for in-app feedback and returns a result (same "service drives a system sheet" shape as `SubscriptionService.purchase()`) |
| `ApplicationStateService` | `UIApplication.applicationState` — `isBackground()`, read live. Its one consumer is the analytics background-delivery gate (§11). It was introduced to gate the tank-completion push, and the rule that outlived that push is worth keeping: read application state at the decision point, never via a view-driven flag, which only a view can set - a launch that connects no scene never sets it, and a background delivery can outrun the view that would |
| `ProtectedDataService` | `UIApplication.protectedDataDidBecomeAvailableNotification` - `becameAvailable()`, a stream of unlocks. HealthSync waits on it only while its last steps probe found Health's store locked, so that one question is asked again on unlock (Features §3.3); never read in a reducer directly |

(Stack §2.4 uses `*Client` for platform-API wrappers and this guide follows that — `*Service` and `*Client` are interchangeable in TCA literature, but pick one and apply consistently.)

**Analytics is a peer dependency in its own SPM target (`Sources/Analytics/`), not part of `AppDependencies`** — see §10.6 for wiring conventions and the `.analytics` reducer modifier.

### 10.4 Calling dependencies from a reducer

Inside the reducer, depend on the protocol and call it from `.run`:

```swift
@Dependency(\.exampleRepository) var exampleRepository
@Dependency(\.subscriptionService) var subscriptionService

case .save:
    state.isLoading = true
    return .run { [date = state.entryDate] send in
        await send(.saveComplete(
            Result { try await exampleRepository.add(on: date) }
        ))
    }
```

**Rules:**
- **Capture state values into the closure** with `[amount = state.draftAmount]` — never reference `state` inside `.run` (Swift 6 strict concurrency forbids it anyway).
- **Wrap the throwing call in `Result { ... }`** and dispatch `.completion(.success/.failure(...))` — never let an effect silently swallow errors.
- **Live values may default to mocks during development** and switch to real implementations near launch (e.g. `SubscriptionClientKey.liveValue = MockSubscriptionClient()` until you're ready to test against StoreKit Sandbox, then flip to `StoreKitSubscriptionClient()`).

### 10.5 Test overrides

In tests, swap implementations via `withDependencies`:

```swift
@Test
func saveSuccess() async {
    let store = await TestStore(initialState: ExampleFeature.State()) {
        ExampleFeature()
    } withDependencies: {
        $0.exampleRepository = .testValue  // or a hand-rolled mock
    }
    await store.send(.save)
    await store.receive(\.saveComplete.success)
    await store.receive(\.delegate.saved)
}
```

If you need a fixture-builder mock more sophisticated than `unimplemented`, define a `.testValue` static on the protocol's `DependencyKey` next to `.liveValue`.

### 10.6 Analytics — the `.analytics` reducer modifier

Analytics lives in its own SPM target (`Sources/Analytics/`). It needs `ComposableArchitecture` for the reducer modifier, and the edge worth avoiding is `AppDependencies` → `Analytics`, which would drag TCA into the one target every product links. The reverse edge is fine and is taken: `Analytics` → `AppDependencies` for `ApplicationStateService`, which the background delivery gate reads (Stack §11). Acyclic, and it costs nothing - every target that links `Analytics` already linked `AppDependencies`, bar the `CreatureSimulation` leaf, which only gains it transitively.

Three pieces:

| Type | Role |
|---|---|
| `AnalyticsService` | `@Dependency`-registered protocol with `track(_:)`, `screen(_:)`, `identify(userId:traits:)`, `reset()`. |
| `AnalyticsServiceImpl(providers: [...])` | Multiplexer — fans every command out to each registered `AnalyticsProvider` in order. The live value registers `[ConsoleAnalyticsProvider()]` in Debug and `[PostHogAnalyticsProvider]` in Release (when a PostHog project token is present in `Info.plist`). Add further providers (Sentry, etc.) by conforming to `AnalyticsProvider` and appending to the array. |
| `.analytics { state, action in ... }` | Reducer modifier that maps actions to `[AnalyticsCommand]` (`.track`, `.screen`, `.identify`, `.reset`). |

**Wiring a feature for tracking — three steps:**

1. Add `"Analytics"` to the feature target's dependencies in `Package.swift`.
2. `import Analytics` in the feature file.
3. Append `.analytics { state, action in ... }` to the reducer body, switching on the actions you want to track:

```swift
public var body: some ReducerOf<Self> {
    BindingReducer()
    Reduce { state, action in
        // ... feature logic ...
    }
    .analytics { state, action in
        switch action {
        case .onLoad:
            return [.screen(.onboarding)]

        case .nextTapped:
            return [.track(.init(
                id: .onboardingNextTapped,
                properties: [.step: .string(state.step.analyticsName)]
            ))]

        case let .delegate(.completed(result)):
            return [.track(.init(
                id: .onboardingCompleted,
                properties: [
                    .healthKitGranted:     .bool(result.healthKitGranted),
                    .notificationsGranted: .bool(result.notificationsGranted),
                ]
            ))]

        default:
            return []
        }
    }
}
```

**Two non-obvious mechanics:**

- **State in the closure is pre-base.** When the inner `Reduce` advances `state.step`, the analytics closure has already run with the *prior* step. That's the right value to record for "user tapped Skip *on* the HealthKit screen" — `state.step == .healthKit` at the moment of the tap.
- **Pre-base is the right read for what an action was taken *against*, and the wrong one for what it *produced*.** A property that names a condition - which screen, which plan, which schedule the tap was made on - wants the pre-base value. A property that counts something the action changes wants the value the action lands on, and has to be computed, because the closure cannot see it. **The failure mode is a correctness nobody can look at and see**: `water_reminders_added` reported `reminder_count: 0` on a first-ever add - the only value it could ever have - and `water_reminders_deleted` reported `1` when the last reminder went, so an add-then-delete pair walked the count *up*. Nothing was even gained by the pre-base read, since on an add the result is always the prior count plus one. The rule that replaced it: **a mutating event reports the state it lands on; a non-mutating one reports the state it found.** Compute the delta beside the base reducer's own mutation so the two cannot drift, and never re-run a dependency (a `uuid()` or a clock) to get there - the closure would consume the generator the reducer is about to use. `GalleryListFeature`'s settled-load report and `water_reminders_toggled`'s `enabled` flag are the same move; the flag half of that pair had been getting it right while its counts did not, which is how the two ended up a step out of phase with each other.
- **`.delegate(...)` actions re-enter the reducer chain.** When a `.run` effect dispatches `.send(.delegate(.completed(...)))`, the new action runs through the chain again — so the `.analytics` modifier observes it on the second pass. Track completion from `.delegate(.completed(let result))` directly: both grant-flow and skip-flow paths funnel through the same delegate, so the event fires exactly once per completion regardless of how the user got there.

**Every new event also decides whether it may leave the app from the background.** `AnalyticsEventId.isDeliverableInBackground` defaults to `false`, so a new case is gated automatically - right for almost all of them, since iOS relaunches the app on its own and the events that fire then record nothing a user did. Put a case on the allowlist only when it records something that genuinely *happened* while backgrounded (a creature growing or a tank completing off a step delivery, the two background-only push events), never merely because it would be nice to have. `AnalyticsBackgroundDeliveryTests` pins the membership, so widening it means editing a test too. Full reasoning in Stack §11.

**Central event registry.** Add new cases to `Sources/Analytics/AnalyticsModels.swift` — never declare per-feature extensions on `AnalyticsEventId` / `AnalyticsParameterId` / `AnalyticsScreen`. The first two are `: String, Sendable` raw-value enums; give every case an explicit `snake_case` raw value so providers get stable identifiers across releases:

```swift
public enum AnalyticsEventId: String, Sendable {
    case onboardingNextTapped         = "onboarding_next_tapped"
    case onboardingHealthKitPrompted  = "onboarding_health_kit_prompted"
    case onboardingCompleted          = "onboarding_completed"
    // ...
}

public enum AnalyticsParameterId: String, Sendable {
    case step                  = "step"
    case granted               = "granted"
    case healthKitGranted      = "health_kit_granted"
    case notificationsGranted  = "notifications_granted"
}

public enum AnalyticsScreen: String, Sendable {
    case onboarding
}
```

`AnalyticsScreen` stays empty until a feature fires its first `.screen(...)`. When that happens, give it `: String, Sendable` and add the case alongside the event/parameter ids.

**View hook: `.onLoad`, not raw `.task`.** Features that fire `.screen(...)` (or any one-shot "load on appear" action) add `case onLoad` to their `Action`, dispatch it from the view with the `.onLoad { store.send(.onLoad) }` modifier, and map it to `[.screen(...)]` (or whatever) in the analytics closure. `.onLoad` is the convenience modifier from `SharedUI/View+Convenience.swift` — backed by an `@State` flag so the action fires exactly once per view identity, even if SwiftUI's underlying `.task` re-fires after backgrounding or a navigation pop+push. Use `.onLoad`, not raw `.task` or `.onAppear`, for any "load on appear" pattern (analytics or otherwise).

**Testing tracked events — fold them into the per-action tests, not a separate suite.** Wire `RecordingAnalyticsProvider` (from `AppTesting`, §16) through a real `AnalyticsServiceImpl` in *every* reducer test, including tests for actions you don't track. Recorded commands are part of an action's contract; asserting them inline with state mutations means a renamed, dropped, or accidentally-added event surfaces in the test that already exercises that action.

**For an action that emits events**, list the expected commands:

```swift
@Test("connectHealthTapped → granted: marks connected, advances to notifications, tracks prompted + resolved")
func connectHealthGrantedAdvancesAndTracks() async {
    let recorder = RecordingAnalyticsProvider()
    let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
        OnboardingFeature()
    } withDependencies: {
        $0.healthKitService = StubHealthKitService(result: .success(true))
        $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
    }

    await store.send(.connectHealthTapped) { $0.isRequestingPermission = true }
    await store.receive(\.healthAuthResponse.success) {
        $0.isRequestingPermission = false
        $0.healthKitConnected = true
        $0.step = .notifications
    }

    await store.finish()                                  // flush the analytics .run effect
    let recorded = await recorder.commands
    #expect(recorded == [
        .track(.init(id: .onboardingHealthKitPrompted)),
        .track(.init(
            id: .onboardingHealthKitResolved,
            properties: [.granted: .bool(true)]
        )),
    ])
}
```

**For an action that's intentionally not tracked**, still wire the recorder and assert `recorded == []`. The empty list locks in the "not tracked" decision so a future contributor adding a stray event fails the test that should catch it:

```swift
@Test("setting selectedSpecies binding to nil clears it (sheet dismissal); does not track")
func bindingClearsSelected() async {
    let recorder = RecordingAnalyticsProvider()
    var initial = EncyclopediaFeature.State()
    initial.selectedSpecies = goldfish
    let store = TestStore(initialState: initial) {
        EncyclopediaFeature()
    } withDependencies: {
        $0.speciesRepository = UnimplementedSpeciesRepository()
        $0.subscriptionService = UnimplementedSubscriptionService()
        $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
    }

    await store.send(.binding(.set(\.selectedSpecies, nil))) {
        $0.selectedSpecies = nil
    }

    await store.finish()
    let recorded = await recorder.commands
    #expect(recorded == [])
}
```

`await store.finish()` is mandatory before reading `recorder.commands` — the `.analytics` modifier dispatches a fire-and-forget `.run { await analyticsService.send(...) }` for non-empty command lists, and `finish()` is what waits for it. It is a no-op when no analytics effect was dispatched, so call it in untracked-action tests too for symmetry.

**Pre-base state and assertions.** The `.analytics { state, action in ... }` closure observes state *before* the inner `Reduce` mutates it. A test asserting on a state-derived analytics property records the pre-base value — for example, `.onLoad` running with an initial entitlement of `.notSubscribed` records `is_premium=false` even when the stubbed subscription service will resolve to `.lifetime` on the next reducer pass. Pin this in the test; don't expect post-fetch values.

---

## 11. SPM target visibility cheat sheet

Per Stack §4.1, every feature is its own SPM target. That makes Swift `internal`-by-default actually do work for you — but you have to mark the small public API surface explicitly:

| Symbol | Visibility |
|---|---|
| The `@Reducer` struct (`ExampleFeature`) | `public` |
| `State` and `Action` types | `public` |
| `Delegate` enum | `public` |
| **Stored properties of `State`** | **unmarked (`internal`)** — reachable inside the feature target (reducer body, view, tests via `@testable import`); invisible to sibling targets |
| `init(...)` on `State` | `public` |
| Hand-picked `mutating reduce(...)` methods | `public` |
| Hand-picked `func ... -> Effect<Action>` helpers | `public` |
| Action cases | `public` (enum cases follow the enum's visibility) |
| Reducer body | `public` |
| The SwiftUI `View` (`ExampleView`) | `public` |
| Subviews, helpers, formatters | `internal` or `fileprivate` |

The `public init() {}` on the reducer struct is required so other targets can instantiate it. The `body` being `public` is required so other targets can compose with `Scope`, `ifLet`, `ifCaseLet`.

---

## 12. File layout per feature target

```
Sources/ExampleFeature/
├── ExampleFeature.swift           // @Reducer + State + Action + Delegate + body + ExampleView
├── ExampleFeature+Effects.swift   // optional — extract long .run blocks once they grow
└── Resources/                      // optional — only if this feature owns a .xcstrings
    └── Localizable.xcstrings

Tests/ExampleFeatureTests/
├── ExampleFeatureTests.swift      // TestStore tests
└── __Snapshots__/                  // swift-snapshot-testing
```

A repository / mapper / service that this feature owns goes in the same target if no other feature uses it; otherwise it lives in `Sources/AppDependencies/`.

---

## 13. Testing

Two test layers per feature: **reducer logic** via TCA's `TestStore`, and **rendered UI** via `swift-snapshot-testing`. Both use Swift Testing (`@Test`, no `@Suite` label needed — the struct name groups the suite).

> **Every code change carries its test change in the same commit.** This is non-negotiable:
> - **Bug fix →** add a regression test that *fails before the fix and passes after*. It proves the bug existed and locks it closed. A fix without a failing-then-passing test is not done.
> - **Behavior or API change →** update every affected reducer/snapshot test in the same change. Never leave a test red, never delete a test to make the suite green, and never leave a test *stale-green* (still passing only because it asserts the old behavior — e.g. an action that used to return `.none` now dispatches an effect; the old `.none` assertion must change).
> - **New action / `case` / `delegate` →** a test per branch, including guards and no-op paths (the exhaustive ethos of §13.1 applies to *coverage*, not just inline assertions).
>
> A commit that edits a reducer without touching its `*FeatureTests` is incomplete by default — call it out explicitly if a change genuinely needs no test (rare). When in doubt, the failing-test-first discipline from the bug-fix rule is the tiebreaker.

### 13.1 Reducer tests with `TestStore` (exhaustive)

> **Default to exhaustive testing.** `store.exhaustivity = .off` is an escape hatch, not a starting point.

The exhaustive pattern asserts state mutations inline in the trailing closure of every `send`/`receive`. The `TestStore` diffs the closure's resulting state against the actual reducer output — drift in either direction fails the test.

```swift
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import Testing

@testable import Onboarding

@MainActor
struct OnboardingFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    @Test("connectHealthTapped → granted: marks connected, advances to notifications")
    func connectHealthGrantedAdvances() async {
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(result: .success(true))
        }

        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.healthAuthResponse.success) {
            $0.isRequestingPermission = false
            $0.healthKitConnected = true
            $0.step = .notifications
        }
    }
}
```

**Required setup:**

- **`@MainActor` on the struct** — `TestStore` is main-actor-bound when the reducer touches main-actor state (most reducers do, transitively via `@ObservableState`).
- **`init() { uncheckedUseMainSerialExecutor = true }`** — forces all async work onto the main serial executor for the duration of the test. Eliminates non-deterministic action ordering when an effect dispatches multiple actions. Provided by `swift-concurrency-extras` via `ComposableArchitecture`'s re-export — no extra import.
- **Hand-rolled stub services** for `withDependencies:` overrides. Define `private struct StubHealthKitService: HealthKitService { ... }` at the bottom of the test file. Keep them simple — one `Result<Bool, StubError>` field is enough for happy/sad path coverage. `StubError` and the canonical `Unimplemented<Service>`/`Inert<Service>` stubs for every `AppDependencies` protocol live in the **`AppTesting`** package target (see §16) — don't redeclare them inline.
- **Same-file `@testable import <Feature>`** — exposes `internal` State stored properties so the trailing closure can write `$0.foo = bar` directly.

**Action-case keypath chains:**

- `await store.receive(\.delegate.completed)` requires `Delegate` to be `@CasePathable` (the `@Reducer` macro covers `Action`, but nested enums like `Delegate` need it explicitly).
- For `Result<Bool, Error>` action payloads, write `Result<Bool, Error>` — **not `Result<Bool, any Error>`**. The `any` form prevents CasePaths from inferring `\.healthAuthResponse.success` and produces a "Generic parameter 'Value' could not be inferred" error.
- To assert payload equality on a delegate action: `await store.receive(\.delegate.completed, expectedPayload)`. The two-argument form takes the expected value (must be `Equatable`) — note that this form does *not* take a state-mutation closure. The closure form (`receive(\.foo) { state in ... }`) is for state mutations only; the second-arg form is for payload equality.

**Never compare a floating-point value against a bare integer literal inside `#expect`.**

`#expect` expands into a generic call that type-checks its two operands *independently*, so the contextual type that would have made the literal a `CGFloat` is gone and it defaults to `Int`. The comparison then resolves to a heterogeneous overload that answers `false` for numerically equal operands, and the diagnostic prints both sides looking identical — `230400.0 == 230400` refusing to hold, which reads as an impossible failure rather than a typing one:

```swift
#expect(StaticParticleMetrics.boundedArea(of: card) == 360 * 640)   // ❌ always false
let cardArea: CGFloat = 360 * 640
#expect(StaticParticleMetrics.boundedArea(of: card) == cardArea)    // ✅
```

It is specific to **integer** literals: `CGFloat < 0.000_01` is fine, because the implicit CGFloat/Double conversion covers a float literal. Pin the expected value to a typed local (or write `CGFloat(...)` inline) whenever the left side is a `CGFloat` or `Double`.

**When to drop exhaustivity:**

Setting `store.exhaustivity = .off` is acceptable only when:
- The reducer fans out to many small state changes you genuinely don't care about (rare).
- Cross-feature integration tests where the parent doesn't own all the children's state.

In every other case, exhaustive is the contract — the test is a complete spec of "what this action does to state, plus what effects fire."

### 13.2 Snapshot tests

Suite-level traits and parameterized tests (per `swift-snapshot-testing`'s own Swift Testing examples):

```swift
#if os(iOS)
import ComposableArchitecture
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import Onboarding

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct OnboardingFeatureSnapshotTests {

    @Test(arguments: OnboardingFeature.Step.allCases, Theme.allCases)
    func snapshot(step: OnboardingFeature.Step, theme: Theme) {
        for device in DeviceConfig.allCases {
            let store = Store(
                initialState: OnboardingFeature.State(startingOn: step),
                reducer: { OnboardingFeature() }
            )
            let host = UIHostingController(
                rootView: OnboardingView(store: store)
                    .preferredColorScheme(theme.colorScheme)
            )
            host.overrideUserInterfaceStyle = theme.uiStyle

            assertSnapshot(
                of: host,
                as: .image(
                    on: device.config,
                    traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                ),
                named: "\(step.label)-\(theme.label)-\(device.label)"
            )
        }
    }
}
#endif
```

**Required setup:**

- **`#if os(iOS)`** — snapshot tests use `UIHostingController` and `UIKit`, both iOS-only. The guard lets the file compile in any cross-platform toolchain run while skipping at runtime where UIKit isn't available.
- **`@Suite(.serialized, .snapshots(record: .missing))`**:
  - `.serialized` — runs tests in declaration order, one at a time. `UIHostingController`-driven rendering touches main actor + offscreen window state in ways that don't parallelize cleanly.
  - `.snapshots(record: .missing)` — sets recording strategy at suite level: record any snapshot that's missing on disk; diff existing references. This is the modern API; replaces per-call `record:` flags. To re-record after intentional UI changes, switch one run to `.snapshots(record: .all)`, regenerate, then revert.
- **Parameterized `@Test(arguments:)`** — Cartesian product produces one test case per `(step, theme)` combination. Each appears separately in the test report and can be re-run individually. Swift Testing's `arguments:` overload tops out at 2 collections; for a 3rd dimension (device), use an inner `for` loop with distinct `named:` parameters so each combination still gets its own reference image.
- **`Sendable` conformance** on parameterized argument types — Swift Testing requires it. Simple enums with no associated values get this for free if you mark them `: Sendable` (or use raw-value enums which inherit it).

**Coverage matrix (per Stack §3.4 / §10):**

Every feature view × every meaningful state × {light, dark} × {iPhone, iPad}. The Onboarding suite produces 5 steps × 2 themes × 2 devices = 20 reference images.

**Language is a fourth axis, on every suite that renders text.** Each snapshot test takes `SnapshotLanguage` as a parameter (never a separate `*Japanese` function — one test, one code path), applies it with `snapshotLanguage(_:)` from `AppTesting` (§16) rather than a raw `.environment(\.locale, …)`, and passes `language:` to `assertSnapshot` so baselines land in **`__Snapshots__/<SuiteFile>/<language>/`**. The image name then only has to describe the rest of the matrix.

**Language is deliberately not crossed with theme.** English carries the full light + dark matrix; every other language renders **light only**. A language baseline asks whether the copy still *fits*, and fit doesn't depend on colour scheme — light/dark is already covered in English — so crossing them would double the count for no new signal. The rule lives in one place, `SnapshotLanguage.themes`; loop that instead of `Theme.allCases` in any suite that takes a language. `ShareCardSnapshotTests` mirrors it for its own `Appearance` axis via `ShareCardFixtures.appearances(for:)`.

The one suite with **no** language axis is `TankBackgroundSnapshotTests` — the water backdrop is gradient, light rays and particles with zero `Text`, so any further language would produce byte-identical images.

**Two limits to keep in mind.** A language snapshot verifies *layout*, never translation correctness - an image diff shows that copy changed, never that it is right, so it is no substitute for the review pass in Stack §3.3. And only strings resolved through `Text` / `TextState` follow the environment locale: anything resolved eagerly with `String(localized:)` reads the *process* language, so it renders in English inside a non-English baseline. The view layer was converted to deferred lookup for exactly this reason (Conventions §14.2) - **stray English in a new non-English baseline is the signal that a call site was missed**, so treat it as a finding rather than as noise. What legitimately remains is the handful of surfaces with no environment to read (Conventions §14.2): the share-card and share-composer text, two accessibility labels, and every date, weekday and month label.

**Dates are the subtle one.** `Text(_:format:)` resolves through the environment locale, but `Date.formatted(…)` and `Calendar.current.shortWeekdaySymbols` read `Locale.autoupdatingCurrent` — the *process* locale. So the activity calendar renders its title as `2026年5月` (a `Text(_:format:)`) directly above a `Mon Tue Wed` weekday row (`shortWeekdaySymbols`) in the same card, and the chart axes and personal-bests date ranges stay English. Nothing is wrong in the app, where the process locale and the environment locale are the same, and number grouping is a separate axis again (`41 390` is the recording machine's *Region*, not its language). Fixing it means threading `@Environment(\.locale)` / `@Environment(\.calendar)` into every formatter for the sake of baseline fidelity alone — deliberately not done. Those are a harness artifact, not a product defect — a mismatch needs the environment locale to differ from the process language, which the app never does (Features §3.21). Fixing it properly means running the test process itself in the target language (`-AppleLanguages`), not per-view plumbing; `String(localized:locale:)` does **not** help, as its `locale` selects formatting for interpolated values rather than the localization table.

**Adding a language is one line of code and a re-record.** Add the case to `SnapshotLanguage`, giving it the **same code the String Catalogs use** (`ja`, `es`, …) — the `locale` is derived from the raw value and the baseline directory is named after it, so a mismatch silently records the wrong language into a plausibly-named folder. Nothing in the suites changes: `@Test(arguments:)` already iterates `allCases`, and `themes` is written against `.en` rather than against a specific other language, so a new case inherits light-only automatically. (The rest of shipping a locale — catalogs, `knownRegions`, the InfoPlist strings — is Stack §3.3.)

**Budget for the files, not the code.** Each language costs roughly **half the English baseline count**, since it drops the dark half: at the current matrix that's ~215 images per language against ~430 for English. Cheap to add, expensive to store and review — and reviewing is not optional on first generation, because a mistranslation and a correct translation are both just "an image that appeared".

**What to actually look at when a new language first records.** In this order, because it's ordered by how much a longer string can hurt:

1. **Fixed canvases** — widget families, watch complications, watch pages. The only places text can genuinely clip rather than reflow.
2. **Side-by-side and fixed-width cards** — the paywall comparison cards, the share cards.
3. **Everything scrollable** — skim only. A longer string just makes the image taller.

Also glance at any **number or date**: those follow the *recording machine's Region*, not the language (`Int.formatted()` / `Date.formatted()` read `Locale.autoupdatingCurrent`). A baseline recorded on an `en_LT` Mac shows `41 390` and `13 May` in every language. That's a property of the harness rather than of the app — real users get their own region's formatting — but it means baselines aren't portable across differently-regioned machines, so don't read it as a localization bug.

**Reference images** live in `Tests/<Feature>Tests/__Snapshots__/`. Commit them so CI diffs against the baseline. Inspect on first generation — the helper `.snapshots(record: .missing)` will silently capture whatever the first run produces, including unintentional layout bugs.

#### 13.2.1 Full-height snapshots for scrollable screens

Onboarding screens fit in a single device viewport, so `assertSnapshot(of: host, as: .image(on: device.config, ...))` works — the captured image equals the device's screen size and shows everything.

**Scrollable screens (paywall, settings, encyclopedia, anywhere a `ScrollView` wraps the content) require a different shape.** `swift-snapshot-testing`'s three layout strategies all break against `ScrollView`:

- `.image(on: device.config, ...)` clips to the device viewport — content below the fold is missing.
- `.image(layout: .sizeThatFits, ...)` (SwiftUI overload) calls `host.sizeThatFits(in: CGSize.zero)` internally; `ScrollView` returns zero because it declines to declare an intrinsic size, and the test fails with *"No image could be generated for this view as its size was zero."*
- `.image(layout: .fixed(width:height:), ...)` clips at the height you guess — and you don't know the right height.

**Heuristics that don't work** (and we tried, so don't waste time on these):
- Walking the view hierarchy to find the inner `UIScrollView` and reading `contentSize.height` — `NavigationStack` inserts its own scroll container with a `contentSize` that matches its bounds, so "largest contentSize" picks the wrong one and "deepest vertical" varies between iOS releases. SwiftUI's lazy rendering can also under-report `contentSize` when the host frame is clamped to the simulator screen.
- Pre-measuring with `host.view.systemLayoutSizeFitting(.compressedSize, .required, .fittingSizeLevel)` — `ScrollView` accepts any vertical proposal, so the measurement is unstable.
- `host.sizingOptions = [.intrinsicContentSize]` — propagates SwiftUI's intrinsic size, which `ScrollView` declines to define. Doesn't fix the root issue.

**The reliable shape: extract the content into its own `View`, then snapshot that directly.**

The runtime view wraps content in `NavigationStack { ScrollView { ... } }` for scrolling and toolbar chrome. The test target wants the inner `VStack` of sections, which has a definite intrinsic content size and snapshots cleanly via `.sizeThatFits`. Refactor the feature so that inner content lives in a separate `internal` view:

```swift
public struct PaywallView: View {

    @Bindable var store: StoreOf<PaywallFeature>

    public init(store: StoreOf<PaywallFeature>) { self.store = store }

    public var body: some View {
        NavigationStack {
            ScrollView {
                PaywallScreenContent(store: store)
            }
            .background(.background)
            .navigationTitle(...)
            .overlay { ... loading spinner ... }
        }
        .onLoad { store.send(.onLoad) }
    }
}

/// The full vertical stack of sections — extracted from `PaywallView` so snapshot
/// tests can render it via `.image(layout: .sizeThatFits)` without fighting
/// `ScrollView`'s lack of intrinsic content size. `internal` so `@testable import`
/// exposes it to the test target.
struct PaywallScreenContent: View {

    @Bindable var store: StoreOf<PaywallFeature>

    var body: some View {
        VStack(spacing: 28) {
            hero
            comparisonCards
            galleryGrid
            // ... every section ...
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
    }
    // ... section helpers as private vars ...
}
```

Then the snapshot test renders the SwiftUI `View` directly — not a `UIHostingController` — using the `.sizeThatFits` SwiftUI strategy with a width-pinning `.frame`:

```swift
@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct PaywallFeatureSnapshotTests {

    @Test(arguments: Variant.allCases, Theme.allCases)
    func snapshot(variant: Variant, theme: Theme) {
        for device in DeviceConfig.allCases {
            let store = withDependencies {
                $0.subscriptionService = InertSubscriptionService()
            } operation: {
                Store(
                    initialState: variant.state,
                    reducer: { PaywallFeature() }
                )
            }
            let view = PaywallScreenContent(store: store)
                .frame(width: device.width)
                .background(.background)
                .preferredColorScheme(theme.colorScheme)
                .environment(\.colorScheme, theme.colorScheme)

            assertSnapshot(
                of: view,
                as: .image(
                    layout: .sizeThatFits,
                    traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                ),
                named: "\(variant.label)-\(theme.label)-\(device.label)"
            )
        }
    }

    enum DeviceConfig: String, CaseIterable, Sendable {
        case iPhone, iPad
        var width: CGFloat {
            switch self {
            case .iPhone: return 390   // iPhone 13 Pro
            case .iPad:   return 1024  // iPad Pro 12.9 portrait
            }
        }
        var label: String { rawValue }
    }
    // ... Variant + Theme enums ...
}
```

**Why each piece matters:**

- **`PaywallScreenContent` (or `<Feature>ScreenContent`) is the snapshot unit.** A `VStack` of sections has a real intrinsic vertical size; `ScrollView` does not. Move scroll/toolbar/`.onLoad` chrome to the outer wrapper view.
- **`.frame(width: device.width)`** pins the width so layout reflects the form factor; height is unconstrained so `.sizeThatFits` returns the natural content height for that width.
- **`.background(.background)`** ensures the snapshot has a solid backdrop. Without it, `.sizeThatFits` may render a transparent canvas and the diff against the reference becomes flaky.
- **`.environment(\.colorScheme, theme.colorScheme)` AND `.preferredColorScheme(theme.colorScheme)`** — both are needed. `.preferredColorScheme` only takes effect inside a `WindowGroup` chain; the `environment` override directly sets the color scheme for views rendered through `ImageRenderer` / `.sizeThatFits` paths.
- **`traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)`** propagates the trait through to UIKit-bridged views (`Material`, asset-catalog colors) so they render the right variant.
- **No `UIHostingController`, no `UIWindow`, no scroll-view hierarchy walking.** All three are sources of fragility — drop them.

**Trade-off accepted:** the snapshot does not include the `NavigationStack` toolbar or the navigation title. That chrome is part of the outer `PaywallView` wrapper which is no longer in the snapshot. Visual regressions on toolbar items aren't caught by these tests — assert a toolbar button's presence in reducer tests via the action it emits (`closeTapped → delegate(.dismissed)`, as the walk-reminders sheet does), not visually. For features where the toolbar contents *are* the regression surface (e.g., a navigation bar with custom title artwork), add a separate `<Feature>ToolbarSnapshotTests` suite that hosts just the toolbar in a fixed-size `.frame`.

**Defensive dependency override.** When the wrapper's `.onLoad { store.send(.onLoad) }` is gone, the inner `PaywallScreenContent` doesn't trigger any async work — but if you ever add a `.task`, `.onAppear`, or `.onLoad` to the inner content, async state mutation can flake the snapshot. Override the relevant `@Dependency` clients with stubs whose async methods suspend forever via `await withCheckedContinuation { (_: CheckedContinuation<Entitlement, Never>) in }`. That guarantees no state mutation between the first frame and snapshot capture.

**`@Shared(.appStorage(...))` requires a single `UserDefaults` instance per suite.** When a feature's `State` contains a `@Shared(.appStorage(...))` property, the snapshot test must override `$0.defaultAppStorage` inside `withDependencies`. The `UserDefaults` object **must be a `static let`** on the test struct — not a fresh `UserDefaults(suiteName:)` call per test invocation. The `@Shared` framework tracks store objects by suite name; if it sees a new object for an already-registered suite, it records an issue and fails the test. Use a UUID in the suite name to isolate from production state:

```swift
@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct SettingsFeatureSnapshotTests {

    private static let snapshotDefaults = UserDefaults(
        suiteName: "SettingsFeatureSnapshotTests.\(UUID().uuidString)"
    )!

    @Test(arguments: Variant.allCases, Theme.allCases)
    func snapshot(variant: Variant, theme: Theme) {
        for device in DeviceConfig.allCases {
            let store = withDependencies {
                $0.defaultAppStorage = Self.snapshotDefaults
                // ...
            } operation: {
                Store(initialState: variant.state, reducer: { SettingsFeature() })
            }
            // ...
        }
    }
}
```

Non-parameterized reducer tests (§13.1) that each run in their own `withDependencies` block can safely call `UserDefaults(suiteName: Self.uniqueSuite())!` inline because each test gets a unique suite name — no reuse means no "new store object for an existing suite" conflict.

**Multi-line `Text` views need `.fixedSize(horizontal: false, vertical: true)`.** Under the `.sizeThatFits` strategy, `Text`'s parent often proposes an ambiguous height (zero or compressed). Without the fixed-size modifier, `Text` collapses to a single line and tail-truncates instead of wrapping — the symptom is *"Your aquarium, cust…"* in the snapshot where the runtime app shows the wrapped two-line title. Apply the modifier to every text that should wrap, including hero titles/subtitles, multi-line button labels, disclosure copy, and any subtitle inside a constrained `HStack` (e.g., a row's text next to an icon). The modifier means "use the natural multi-line height at the proposed width" — it doesn't break runtime layout because the runtime view inside `ScrollView` already gets a definite-width proposal. Card body copy that's already wrapped via `.fixedSize` at runtime (e.g., feature-list strings inside cards) doesn't need to be touched — only the texts that lived in flexible-height containers.

**When the runtime view has no `ScrollView` or `NavigationStack`** (e.g., Onboarding's full-screen `TabView`), the original `UIHostingController` + `.image(on: device.config, ...)` shape from §13.2 is fine. The extraction-and-`.sizeThatFits` shape only applies when the content is taller than the viewport.

#### 13.2.2 Snapshotting alert states

`SwiftUI.alert(_:)` and `confirmationDialog(_:)` present via `UIAlertController` / `UIWindow` overlays — a separate window outside the host view's layer tree. `UIHostingController.snapshotView(afterScreenUpdates:)` (which `swift-snapshot-testing`'s `.image(on:)` uses) captures the host view's tree only, so **the system alert is invisible in the resulting image**. The reducer test asserts the right `AlertState` was constructed via `expectedErrorAlert(title:message:)` from `AppTesting` (per §13.1), but the visual baseline shows just the dimmed underlying screen with no alert card.

**Heuristics that don't work** (and we tried, so don't waste time on these):

- `.regularMaterial` / `.ultraThinMaterial` for the card background — relies on backdrop blur, which is spotty under `UIHostingController.snapshotView` and often renders as transparent.
- `content.overlay { ... }` for the dimmer + card — `.overlay` sizes to the content frame, which under a `NavigationStack` competes with safe-area insets and can render at zero or clipped size. The card text shows but the dimmer and card chrome don't.

**The reliable shape: the `SnapshotAlertOverlay` `ViewModifier` from `AppTesting`** — wraps content in a `ZStack` and draws an opaque alert card. See §16.

The runtime view keeps `.alert($store.scope(\.errorAlert.alert, action: \.errorAlert.alert))` per §6.3 — that's what users see. The snapshot test wraps the inner content view (e.g. `<Feature>Content` per §13.2.1) with `SnapshotAlertOverlay` parameterized for the feature's title / message:

```swift
// In <Feature>FeatureSnapshotTests.swift
import AppTesting

let host = UIHostingController(
    rootView: ExampleContent(store: store)
        .modifier(SnapshotAlertOverlay(
            showing: variant == .errorAlert,
            title: ExampleFeature.errorTitle,
            message: ExampleFeature.saveFailedMessage
        ))
        .preferredColorScheme(theme.colorScheme)
)
```

`okTitle` defaults to `ErrorAlert.okTitle` from `SharedUI`, so callers usually don't pass it.

**Why each piece of the modifier matters** (lifted from [`Sources/AppTesting/SnapshotAlertOverlay.swift`](../Sources/AppTesting/SnapshotAlertOverlay.swift)):

- **`ZStack { content; dimmer; alertCard }`** — wrapping at the modifier level (rather than `content.overlay { ... }`) gives the dimmer and card a sibling layout context with the content. Safe-area math from any enclosing `NavigationStack` doesn't shrink the dimmer to zero.
- **`Color.black.opacity(0.4).ignoresSafeArea()`** — opaque enough to read as "modal blocker," ignores safe areas so it covers the entire device viewport including the navigation bar region.
- **`Color(uiColor: .secondarySystemBackground)` for the card** — solid, light-grey-on-light / dark-grey-on-dark, no material blur dependency. Drops the `.regularMaterial` that doesn't render reliably under `snapshotView`.
- **Hardcoded 270 pt width** — matches the iOS system alert width on iPhone. Cards stay the same width on iPad (iOS system alerts also stay narrow on iPad), so a single value works across the device matrix.
- **`.shadow(color: .black.opacity(0.25), radius: 16, y: 6)`** — visual separation from the dimmer; without it, on dark backgrounds the card edge can disappear.
- **Title / message come from the feature's `static let` `TextState` constants** (`ExampleFeature.errorTitle`, `ExampleFeature.saveFailedMessage` per §14.2) — not hardcoded English, and not eagerly-resolved `String`s. The overlay renders them with `Text(_: TextState)`, so they follow the suite's language axis and the snapshot reflects the same localized copy the system alert would show.

**Trade-off accepted:** the snapshot card is an approximation of the iOS system alert chrome, not a pixel-perfect match. Visual regressions on the actual `UIAlertController` rendering (e.g. an iOS 26 redesign) aren't caught by these tests. That's fine — the alert chrome is OS-controlled anyway; what we want to catch is regressions in the *content* (wrong title, wrong message, wrong OK label) and the test does that. For features where the alert content is critical, this is enough; for features where the visual fidelity of the system alert matters, manual TestFlight verification is the canonical check.

**The errorAlert variant's pre-set `state.errorAlert.alert = AlertState { ... }`** stays in place — it ensures the reducer's view layer (which has the real `.alert(...)` modifier) would render at runtime. The system alert tries to present, fails to capture, and the synthetic overlay shows on top of nothing. No interaction; both paths coexist.

#### 13.2.3 Liquid Glass surfaces in snapshots

Liquid Glass — `.buttonStyle(.glassProminent)`, `.glassEffect(...)` — **does not render in the offscreen snapshot path.** A glass *button style* blanks the entire `UIHostingController` capture (the screen comes out empty/white); a glass *fill* renders transparent, and because `.foregroundStyle(.secondary)` text over it uses vibrancy that `ImageRenderer` drops, cards come out backgroundless with their secondary/body text missing (the `.primary` titles survive). Reduce Transparency — the real "make glass opaque" lever — is a **read-only** environment value a test can't inject, so there's no way to force the OS to fall back. The fix is an app-side opaque fallback gated by a writable flag:

- **Glass is applied only through the two `SharedUI` helpers** — `glassProminentButtonStyle()` and `glassSurface(in:interactive:)` (Stack §3.0), never the raw APIs. Each reads a writable `@Environment(\.pixfinGlassEnabled)` (default `true`) *and* `\.accessibilityReduceTransparency`, and renders **glass** only when glass is enabled and Reduce Transparency is off; otherwise it renders an **opaque** surface (`.borderedProminent` for buttons, an opaque `.secondarySystemBackground` fill for surfaces). The opaque fill is deliberately **not** `.regularMaterial` — material renders transparent offscreen and drops vibrancy text (the bug above); an opaque background renders reliably and gives secondary text proper contrast.
- **Every snapshot suite whose views contain glass applies `.snapshotGlassDisabled()`** — an `AppTesting` `View` helper that sets `pixfinGlassEnabled = false` — to the view passed to `assertSnapshot`. That's the seam that swaps glass for the opaque stand-in at snapshot time. It's applied on top of the existing appearance modifiers (right after `.preferredColorScheme(...)`), so it composes with the light/dark + device matrix.

**Trade-off accepted:** baselines show the opaque stand-in, not real glass — glass genuinely can't be captured offscreen, so the tests catch layout/content regressions on the material-equivalent while the glass appearance itself is verified manually on device / TestFlight. Because the fallback *is* the Reduce-Transparency rendering, a user with Reduce Transparency on sees the very same opaque surfaces the snapshots do.

**Adding a new glass surface** (checklist): route it through the two helpers (not raw `.glassProminent` / `.glassEffect`); give an interactive one a `.contentShape` (Stack §3.0 hit-testing gotcha); and if it lands in a snapshot suite that didn't already contain glass, add `.snapshotGlassDisabled()` to that suite.

#### 13.2.4 SpriteKit layers in snapshots

A `SpriteView` renders **nothing** through the offscreen capture (it is Metal), so every SpriteKit layer a view can contain has a writable environment seam and an `AppTesting` helper that turns it off, the same shape as the glass seam above:

- **`.snapshotTankParticlesDisabled()`** (`pixfinTankParticlesEnabled`) - `TankBackgroundView` drops its ambient particle field and far-plane blobs and renders its gradient alone. Nothing stands in for the particles, which are atmosphere.
- **`.snapshotCreatureScenesDisabled()`** (`pixfinCreatureScenesEnabled`) - `CreatureShowcaseView` swaps its live scene for the same sprites **at rest**, laid out in SwiftUI from the `CreatureShowcaseLayout` the scene uses too. Creatures are the subject of the picture, so unlike the particles they get a stand-in: a baseline of empty water would pass whatever the showcase stopped drawing.

Apply both to any suite whose views contain the layer. The motion itself - the swim, the reactions, the plume - has no snapshot surface and is verified on device.

### 13.3 Test-only access on `State`

Test files use `@testable import <Feature>` to reach `internal` symbols. State stored properties are `internal` (per §3) so the trailing-closure form `{ $0.foo = ... }` works directly. Convenience inits like `init(startingOn step: Step)` are also `internal` — fine for tests, hidden from sibling features.

**Don't expose stored properties as `public`** just to make tests easier. The package boundary is the encapsulation; `internal` + `@testable` is the canonical pairing.

### 13.4 Every test target must be listed in `AllTests.xctestplan`

When you add a new `.testTarget(...)` to `Package.swift`, add a matching entry to `Tests/AllTests.xctestplan` in the **same change**. The xctestplan is the canonical "all tests" run target — anything not listed there silently doesn't run when developers (or CI) hit ⌘U on the AllTests scheme. A test target that builds and passes its own `swift test` invocation but isn't in the xctestplan is invisible to the team's actual test workflow, which means it rots until someone notices a regression in production.

The entry shape:

```json
{
  "target" : {
    "containerPath" : "container:",
    "identifier" : "<Name>Tests",
    "name" : "<Name>Tests"
  }
}
```

`containerPath` is always `"container:"` (the package itself); `identifier` and `name` both match the `name:` argument of the `.testTarget(...)` declaration in `Package.swift`. The two strings are duplicated by Xcode's tooling — keep them in sync.

**PR-review heuristic:** every `.testTarget(name: "FooTests", ...)` line in `Package.swift` must appear in `Tests/AllTests.xctestplan`. Treat a missing entry as a build failure — it's the equivalent of code that compiles but isn't reachable from `main`. The same rule applies to *renaming* a test target: update both files in lockstep.

### 13.5 End-to-end UI tests (XCUITest) — accessibility identifiers

The third testing layer is **XCUITest** (`PixfinUITests/`), driving the real built app on the simulator. The e2e *infrastructure* — the target + test plan, determinism, the SpriteKit caveat, the DEBUG permission mocks — lives in Stack §10.1. This section is the *authoring* contract: making a feature's views drivable.

**Every interactive control a test needs gets a stable `accessibilityIdentifier`.** XCUITest can select by visible text, but text is brittle — it breaks on copy edits and won't survive localization. `accessibilityIdentifier` is the gold standard.

**Identifiers live in one central registry, namespaced per feature** — `Sources/SharedUI/AccessibilityID.swift`, a `public enum AccessibilityID` with a nested enum per feature. This mirrors the central analytics-id registry (§10.6 / `AnalyticsModels.swift`): never declare identifier strings ad-hoc in feature targets. Every feature already depends on `SharedUI` — and so does the `PixfinUITests` target, so tests reference the same constants type-safely.

```swift
public enum AccessibilityID {
    public enum Onboarding {
        public static let root = "onboarding"
        public static let healthKitConnect = "onboarding.health-kit.connect"
        // …
    }
}

// In the view:
Button { store.send(.connectHealthTapped) } label: { /* … */ }
    .accessibilityIdentifier(AccessibilityID.Onboarding.healthKitConnect)
```

**Rules:**

- **Reference the constants, not the literals.** Tests link `SharedUI` and use `AccessibilityID.Onboarding.*`, so renaming a value updates app + test in lockstep. The string *values* still matter as the on-screen contract — freeze a shipped value the same way as analytics ids and `Species.id`.
- **What to tag:** every interactive control a test drives (buttons, text fields, toggles, tab items) plus a per-feature root anchor for "is this screen shown" checks. **Icon-only controls are the priority** — an `Image(systemName:)` button has no text, so text selectors *can't* reach it. Decorative images stay `.accessibilityHidden(true)`.
- **Adding an identifier needs no Swift unit test.** It renders nothing, so snapshot baselines are unchanged and reducer behavior is identical — a genuine "needs no test" case (flag it explicitly per §13). The **XCUITest is the verification**, run in Xcode after the app is rebuilt.
- **Cover scenarios, not just the happy path.** Each screen gets a test per meaningful path - e.g. onboarding has a test for each answer the Health sheet can lead to on the plan page (the reader's week, and the no-steps ask with its "Not now"; HealthKit's own screen has no in-app skip, so it always proceeds through Apple's sheet), one for a request that throws, and a first-launch-scene check. The permission CTAs are deterministic only because their services are mocked in DEBUG (Stack §10.1).
- **Branches the UI can't reach belong in `TestStore`, not XCUITest.** With the DEBUG permission mocks always granting, the *denied* and *error-alert* paths aren't reachable from the UI — cover them in reducer tests with a denying/throwing stub (§13.1). The two layers are complementary, never redundant.

#### 13.5.1 SwiftUI → XCUITest element-query gotchas

SwiftUI's accessibility tree doesn't map 1:1 to the XCUITest element types you'd expect — `.accessibilityIdentifier` doesn't always land where you think, and one SwiftUI control can surface as several elements (or none). Every trap below has actually bitten Pixfin's suite. **When an element "isn't found" or a count is wrong, dump `print(app.debugDescription)` from the test first** — it prints every element's type / id / label and makes the cause obvious in seconds (it's how each of these was diagnosed).

- **Anchor a feature's root id on a real accessibility element, never a bare `VStack`/`HStack`.** `.accessibilityIdentifier` on a *non-element container* propagates down and **overrides every descendant leaf's id** — a root id on a sheet's content `VStack` silently rewrote every button / count / icon id beneath it to the container's value (and re-exposed an `.accessibilityHidden` image). Put root anchors on a `ScrollView` or `List`/`CollectionView` — an element that holds the id itself and doesn't leak it into children (Tank's root is on its `ScrollView`; WalkReminders' is on its `List`).

- **A row's `.accessibilityIdentifier` doesn't reach the `.cell`.** `app.cells.matching(identifier:)` returns 0. Make a *non-interactive* row queryable by collapsing it to one element — `.accessibilityElement(children: .combine)` + the id — then query `app.descendants(matching: .any).matching(identifier:)`. **Never combine an interactive row** (one containing a `DatePicker`/`Toggle`) — combining destroys the child controls; count a distinctive child instead (below).

- **A `List` section header is itself a `.cell`.** So `app.cells` is offset (4 cells for 3 rows) and `app.cells.firstMatch` is the header (no swipe actions — a swipe there does nothing). Skip it: `…cells.element(boundBy: 1)`.

- **A sheet presented over another sheet keeps *both* in the tree.** `app.cells` / `app.switches` / `app.datePickers` span the presenter underneath too — scope to the target list: `app.collectionViews[<rootId>].cells.element(boundBy:)`.

- **A SwiftUI `Toggle` surfaces as two nested `Switch` elements** → `app.switches.count` is *double* the toggle count. Count a one-per-row control instead (Pixfin counts reminder rows via `app.datePickers`).

- **XCUITest counts only on-screen elements.** A list that grows unbounded across runs (e.g. a persisted `@Shared` slice) scrolls past the viewport and the count goes stale — reset it to a known small state in the launch hook; never assert a count on a scrolling list.

- **A button that swaps its label for a spinner** (`if isLoading { ProgressView() } else { Text(…) }`) goes nameless for VoiceOver *and* may expose no id-bearing element to XCUITest. Keep an always-present label with the spinner overlaid — `Text(…).opacity(isLoading ? 0 : 1).overlay { if isLoading { ProgressView() } }` — which fixes both the §6.9 nameless-while-loading issue and the query. (Pinning `.accessibilityLabel` per §6.9 covers the VoiceOver half alone.)

- **Reading `exists` and then `label` races an element that is leaving.** Each read resolves the element afresh, and XCUITest answers the label of an element it cannot find with a *test failure* ("Failed to get matching snapshot: No matches found…"), not an empty string - so an element that leaves between the two reads fails the test, and whether a run hits it depends only on where the swap falls. The whole-walk completion test did exactly this, polling the active tank's caption while the celebration replaced it: it passed one run and failed the next. For anything that can leave mid-read, read it once through `labelIfOnScreen` (`try? element.snapshot()`), which throws for a missing element instead of failing.

**Shared helpers live on `PixfinUITestCase`** (don't re-roll them per suite): `element(_:)` / `tapAny(_:)` — type-agnostic id lookup via `descendants(matching: .any)`, for elements that aren't `.buttons`/`.cells` or whose type is uncertain; `assertCount(_:equals:)` / `assertLabelChanges(_:from:)` — `XCTNSPredicateExpectation` waits for an async count/label change (the UI lags the tap when a write goes through an effect); `labelIfOnScreen` - an element's label from one snapshot, nil once it has gone, for polling something that can leave (above). Drive deterministic state through DEBUG `UITestLaunchArgument` flags applied in `AppLaunch.bootstrap()`; never depend on state persisted from a prior run (§13.5.2, Stack §10.1).

#### 13.5.2 Determinism: every persisted `@Shared` slice is reset at launch

The simulator keeps the App-Group container and `UserDefaults` between launches, so a persisted `@Shared` slice written by one test survives into the next - silent cross-run contamination. A leftover tank or step count skews a bar; a persisted premium entitlement makes a "free tier" test pass spuriously; accumulated reminders scroll off-screen and throw off counts. **An e2e test must never depend on what a prior run left behind.**

The rule: **every persisted slice is wiped to its default on every UI-test launch, before any seeding.** `PixfinUITestCase.launch()` sets an always-on `uiTestRun` flag, and `AppLaunch` keys a single `resetPersistedSharedState()` off it that resets *all* persisted slices - `currentTank`, `iapEntitlements`, `soundEnabled`, `daysActive`, the lifetime counters, the plan's first day (`planStartedOn`, so the app seats the run's own day), `hasSeenOnboarding`, the onboarding tour's answers (`onboardingProfile`), today's walk, its goal and its cheered day (`dailyWalk`, `dailyWalkGoal`, `dailyWalkCheeredDay`), the walk-reminders file (still `water-reminders.json`) - to the DEBUG `default:` from `SharedKeys.swift`. The seed flags (`seedActiveTank`, `seedNearCompleteTank`, `premiumEntitlement`, …) then layer *positive* state on top. Net effect: a test gets exactly what it seeds and nothing else.

Authoring consequences:

- **Seed flags only add - they never reset.** `seedActiveTank` seats a tank and does *not* clear reminders (the baseline already did). Don't reintroduce per-flag resets; the reset belongs in one place, `resetPersistedSharedState()`.
- **A seed that completes a tank does it on a delay.** `seedNearCompleteTank` seats a tank one step short of its budget and has the DEBUG HealthKit mock deliver the last step about four seconds after launch (`MockHealthKitService.rampSteps`): completing during launch would swap the tank for the celebration before anything had rendered it, and a test waiting on the transition would have nothing to see.
- **A new persisted `@Shared` key must be added to `resetPersistedSharedState()` in the same change**, or it can leak across runs. The lone exception is the in-memory `galleryRecords` slice — it resets itself each launch (and `AppLaunch` re-seeds it).
- **There is no "reset" flag.** The clean slate is unconditional, so create-tank tests just `launch(onboardingSeen:)` — the empty Tank is the default, no `resetTankState` needed.

---

## 14. Localization

Pixfin uses **per-feature String Catalogs** (Stack §3.3): each feature target owns `Sources/<Feature>/Resources/Localizable.xcstrings`. Every feature's catalog uses the same filename (`Localizable.xcstrings`) — there is no collision because each catalog is isolated inside its own target's `Bundle.module`. Naming the file `Localizable` matches SwiftUI's default `tableName: nil` lookup, so view code stays terse.

### 14.1 The default-table convention

SwiftUI's `Text(_ key:bundle:)` and Swift's `String(localized:bundle:)` both default to **`tableName: nil`** → the `Localizable` table. Because our per-feature file *is* `Localizable.xcstrings`, the defaults work. Call sites just pass `bundle: .module`:

```swift
Text("Onboarding.Concept.GetStarted", bundle: .module)
```

```swift
String(
    localized: "Onboarding.Error.HealthKit",
    bundle: .module
)
```

No `tableName:` argument, no helper wrapper, no boilerplate.

### 14.2 Never resolve a displayed string eagerly — defer the lookup

**The rule: anything the user will read must reach the screen as a `Text` or a `TextState`, never as an already-resolved `String`.** The two APIs pick their language from different places, and the difference is invisible until it isn't:

| API | Resolves against |
|---|---|
| `Text(_:bundle:)`, `TextState(_:bundle:)`, `LocalizedStringKey` | the **SwiftUI environment locale** |
| `String(localized:)`, `NSLocalizedString` | `Bundle.preferredLocalizations` — the **process language** |

In the running app the two agree, so an eager `String` looks fine. They diverge wherever the environment locale is set independently — which is exactly what the language axis of a snapshot suite does (§13.2), so an eagerly-resolved fragment renders in English inside a Japanese baseline while everything around it translates.

**Two shapes cover every case.** Both keep the lookup lazy *and* stay assertable from a test target, which is the reason the old `static let String` pattern existed:

- **Alert copy → `TextState`.** `TextState` stores the key, bundle and table and resolves at render time, so a `static let` is safe:

  ```swift
  extension ExampleFeature {
      static let errorTitle = TextState("Example.Error.Title", bundle: .module)
      static let saveFailedMessage = TextState("Example.Error.SaveFailed", bundle: .module)
  }
  ```

  `ErrorAlert.show(title:message:)` takes `TextState`, and `expectedErrorAlert(title:message:)` in `AppTesting` builds the matching `AlertState` from the same constants.

- **Status/error copy held in `State` → a small enum, not a `String`.** Store *which* message, not the message:

  ```swift
  enum RestoreMessage: Hashable, Sendable {
      case restored, nothingToRestore, failed

      var textKey: LocalizedStringKey {
          switch self {
          case .restored:         "Settings.Restore.Restored"
          case .nothingToRestore: "Settings.Restore.Nothing"
          case .failed:           "Settings.Restore.Failed"
          }
      }
  }
  ```

  The view renders `Text(message.textKey, bundle: .module)`; the test asserts `$0.restoreMessage == .restored`, which reads better than a string comparison anyway.

**For a key computed at runtime, pass the key as a parameter.** `LocalizedStringKey` has two initializers, and writing a literal-with-interpolation inline silently selects the wrong one — `LocalizedStringKey("Encyclopedia.Species.\(id).Fact")` takes the `StringInterpolation` overload, which turns the id into a `%@` placeholder and renders the raw key. Hand the assembled `String` to `init(_ value: String)` through a helper instead:

```swift
private func speciesText(_ key: String) -> Text {
    Text(LocalizedStringKey(key), bundle: .module)
}
```

**To interpolate one localized fragment into another, interpolate the `Text`,** so both halves resolve through the environment:

```swift
Text("Widget.Day.Stage \(dayNumber) \(Text(LocalizedStringKey(stage.nameKey), bundle: .sharedUI))", bundle: .module)
```

**When an eager `String` really is correct:** a value that leaves the view layer entirely and has no environment to read — notification content (§3.21), the share-sheet composer caption, and `.accessibilityLabel`. Use `String(localized:bundle: .module)` there and accept the process language, which is the right answer for all three. Note the bundle argument is still mandatory: `Bundle.module` is per-module, so a test target that rebuilds the string gets its own empty bundle and the raw key back — route through a constant on the feature.

### 14.3 Localization checklist

- [ ] Per-feature catalog file named `Sources/<Feature>/Resources/Localizable.xcstrings` (literally `Localizable`, regardless of feature name — each target has its own bundle so files don't collide).
- [ ] Declared as `.process("Resources")` resource in `Package.swift`.
- [ ] Every user-facing `Text` / `Label` / alert title uses `bundle: .module`, no hardcoded literals.
- [ ] Nothing the user reads is resolved eagerly: alert copy is a `TextState` constant, State-held messages are an enum of cases (per §14.2), and any runtime-assembled key goes through a `LocalizedStringKey(_ value: String)` helper.
- [ ] Snapshot tests render translated strings, not keys — and the non-English baselines are free of stray English.

### 14.4 Anti-patterns

- ❌ **`Text("key")` with no bundle.** Without `bundle: .module`, SwiftUI looks at the main app bundle, which doesn't have the feature's catalog. Always pass `bundle: .module`.
- ❌ **`String(localized:)` for anything displayed.** It reads the process language, so it renders English inside a non-English snapshot while the surrounding chrome translates — and it would freeze in the launch language under any future live switch. Use `Text` / `TextState` (§14.2). The narrow exceptions are notification content, share-composer text, and accessibility labels, none of which have an environment to read.
- ❌ **`LocalizedStringKey("Some.Prefix.\(value).Suffix")`.** The interpolation selects the `StringInterpolation` initializer, which turns `value` into a `%@` placeholder and looks up a key that doesn't exist — the screen renders the raw key. Build the `String` first and pass it to `LocalizedStringKey(_:)` (§14.2).
- ❌ **`String(localized:locale:)` to force a language.** The `locale` argument formats *interpolated values*; it does not select the localization table. It compiles, changes nothing, and looks like a fix.
- ❌ **Renaming the file to `<Feature>.xcstrings`.** Looks more "namespaced" but creates a custom table name (`<Feature>`) that every call site must thread through `tableName:`. Pure boilerplate cost; the per-target `Bundle.module` already namespaces strings cross-target. Stack §3.3 mandates `Localizable.xcstrings` per feature.
- ❌ **Hardcoding English strings in tests.** `$0.errorMessage = "Couldn't connect to Apple Health…"` looks fine until you add Spanish — now the test fails on locale change, not on a real bug. Always reference the constant.

### 14.5 Info.plist strings — `InfoPlist.xcstrings`, not bare xcconfig values

User-facing values that surface through Info.plist (permission prompts, app display name, copyright, etc.) live in **`<Target>/Localization/InfoPlist.xcstrings`**, never as bare `INFOPLIST_KEY_*` values in xcconfig files or pbxproj build settings.

**Per Apple target, one catalog at the target's source root:**

```
App/Localization/InfoPlist.xcstrings        // iOS app target
Widget/Localization/InfoPlist.xcstrings     // widget extension target (when needed)
Watch/Localization/InfoPlist.xcstrings      // watchOS target (when needed)
```

Each catalog is added to *its own target's* resources — they don't collide because the iOS app, widget, and watch each ship their own Info.plist.

**Keys that belong in the catalog (any user-facing Info.plist value):**

- All `NS*UsageDescription` strings — `NSHealthShareUsageDescription`, `NSHealthUpdateUsageDescription`, etc. These appear inside iOS system permission sheets and must localize per-locale.
- `CFBundleDisplayName` — the home-screen / widget-picker / watch-app-list label. The value the user reads when they look for the app. Keep `CFBundleName` here too as a fallback (iOS reads `CFBundleDisplayName` first, then falls back to `CFBundleName`).
- `NSHumanReadableCopyright` — if non-empty.

**Keys that stay in xcconfig (non-localizable, structural):**

- `UIApplicationSceneManifest_Generation`, `UIStatusBarStyle`, `UISupportedInterfaceOrientations`, `UILaunchScreen_Generation` — booleans / enums, not user-visible text.
- `WKCompanionAppBundleIdentifier` — internal identifier wiring on the watch target.
- `MARKETING_VERSION`, `CURRENT_PROJECT_VERSION` — derived build metadata.

**Why xcconfig values can't be localized:** an `INFOPLIST_KEY_NSHealthShareUsageDescription = …` line in an xcconfig is the *literal* string baked into Info.plist at build time. iOS has no way to swap it per locale. The xcstrings catalog provides the per-locale lookup; iOS resolves the catalog entry first and only falls back to the xcconfig value if no catalog match exists.

**Mixing both is fine.** A common safe pattern: keep an English fallback in xcconfig (so the build succeeds even before the catalog is wired into the target's resources) and put the canonical localized values in the catalog (which override at runtime when present). The xcconfig comment must say so explicitly so future contributors know the catalog is the source of truth.

**Anti-patterns:**

- ❌ **Bare `INFOPLIST_KEY_NSHealthShareUsageDescription` in xcconfig with no catalog entry.** Ships only English. Fails App Store review for localized markets the moment Pixfin adds a non-English locale.
- ❌ **`CFBundleDisplayName = "PixfinWidget"` hardcoded in pbxproj.** The widget-picker label is user-facing, so it must localize. Move the value into a `Widget/Localization/InfoPlist.xcstrings` and let `INFOPLIST_KEY_CFBundleDisplayName` either reference it via the catalog or stay only as an English fallback.
- ❌ **One shared catalog across all targets.** Each target has its own Info.plist, so each needs its own InfoPlist.xcstrings. Don't symlink, don't `#include`, don't try to share. Duplicate the small set of keys that genuinely repeat across targets.

---

## 15. Checklist for a new feature

- [ ] One `*Feature.swift` file with `@Reducer struct`, `@ObservableState struct State`, `enum Action: BindableAction, Sendable`, and `enum Delegate: Equatable` (if it has any cross-feature events).
- [ ] **Stored properties in `State` are unmarked (`internal`)** — never `public` (don't leak across targets), never `fileprivate` (don't break `TestStore` exhaustive testing or in-target consumption from views/tests).
- [ ] All side effects go through `@Dependency` — no inline `URLSession`, `HKHealthStore`, `Transaction.currentEntitlements`.
- [ ] The reducer never handles its own `delegate(...)` cases; only the parent does.
- [ ] If a parent needs to push a value into this feature's already-mounted state, you exposed a `public mutating func reduce(...)` for it — not raw cross-target property writes.
- [ ] Errors flow through a `Result.failure → ErrorAlert` path; no silent failures.
- [ ] If the feature is a list-detail flow, you authored a `*NavigationStackFeature` to own the path and intercept child delegates.
- [ ] If the feature is presentable from anywhere (paywall, encyclopedia), it depends on **zero other feature targets**.
- [ ] Unit tests are **exhaustive** (no `exhaustivity = .off`): every `Action` case that mutates state has a `TestStore.send { $0.foo = ... }` covering it; every effect has `TestStore.receive` for both success and failure paths (per §13.1).
- [ ] Snapshot tests in both light and dark, both iPhone and iPad size classes (per Stack §10 and §13.2).
- [ ] Interactive controls (buttons, fields, toggles, tab items — especially icon-only ones) carry an `accessibilityIdentifier` from the central `AccessibilityID` registry so XCUITest e2e tests can drive them; cover the meaningful scenarios per screen, not just the happy path (per §13.5).
- [ ] If the feature has motion/animation, `accessibilityReduceMotion` is observed in the view and threaded through `State` (never read from `UIAccessibility`/`traitCollection` in a reducer or scene); vection-inducing motion is suppressed under it with an equivalent non-motion cue preserved; the RM path has a reducer test, or the change explicitly flags it as render-side manual-verify (per §6.8).
- [ ] VoiceOver reads correctly (per §6.9): decorative imagery is `.accessibilityHidden(true)`, every actionable control stays labeled (including loading states), screen titles are `.isHeader`, selectable cells announce selection via `.accessibilityAddTraits(.isSelected)`, and in-place navigation moves `@AccessibilityFocusState` to the new screen. View-only → no Swift test; flag it for manual Accessibility-Inspector / VoiceOver verification.
- [ ] If the feature has user-facing strings, the catalog is at `Sources/<Feature>/Resources/Localizable.xcstrings` and every `Text` / `Label` call passes `bundle: .module` (per §14.1). Nothing displayed is resolved eagerly with `String(localized:)` — alert copy is a `static let TextState`, and reducer-held messages are an enum the view renders (per §14.2).
- [ ] If the feature emits analytics events, you appended `.analytics { state, action in ... }` to the reducer body, added new cases (with explicit `snake_case` raw values) to `Sources/Analytics/AnalyticsModels.swift`, and added `"Analytics"` to the feature target's dependencies in `Package.swift` (per §10.6).
- [ ] One-shot startup actions (analytics screen events, initial loads, etc.) are dispatched from the view via `.onLoad { store.send(.onLoad) }` from `SharedUI/View+Convenience.swift` — never raw `.task` or `.onAppear` (per §10.6).
- [ ] Every reducer test wires `RecordingAnalyticsProvider` through a real `AnalyticsServiceImpl`. Tracked actions assert the expected `[AnalyticsCommand]`; untracked actions assert `recorded == []` to lock in the "not tracked" decision. No analytics-only test suite (per §10.6 / §16).

---

## 16. The `AppTesting` package target

Shared testing helpers live in [`Sources/AppTesting/`](../Sources/AppTesting/) — its own SPM target, declared in `Package.swift` as a regular `.target` (not a `.testTarget`) so any test target can declare it as a dependency. Only test targets list it in their `dependencies:` array; production code never depends on it.

What it provides:

| Helper | Purpose |
|---|---|
| `Theme` (light/dark) | Snapshot test parameter axis — `colorScheme`, `uiStyle`, `label`. iOS-only. |
| `SnapshotLanguage` (en/de/es/fr/it/pt/ja/zh-Hans) + `snapshotLanguage(_:)` + `snapshotDirectory(_:)` + an `assertSnapshot(…, language:)` overload | Language axis for snapshot tests. `themes` gives the per-language theme list (English light + dark, others light only); the overload writes baselines into `__Snapshots__/<Suite>/<language>/`, which the library's own `assertSnapshot` can't do. See §13.2 for the policy and the two limits. |
| `DeviceConfig` (iPhone/iPad) | Snapshot test parameter axis — exposes both `config: ViewImageConfig` (for `.image(on:)` per §13.2) and `width: CGFloat` (for `.image(layout: .sizeThatFits)` per §13.2.1). iOS-only. |
| `StubError` | A trivial `Error, Equatable, Sendable` enum (`case boom`) for failure-path stubs. |
| `LCRNG` | A seeded `RandomNumberGenerator`. Pass `WithRandomNumberGenerator(LCRNG(seed: 1))` as `withRandomNumberGenerator` in any test whose reducer reaches a random pick - a creature reaction, a completed tank's celebration beat - since that dependency records an issue when read unset. |
| `expectedErrorAlert(title:message:)` | Builds the `AlertState<ErrorAlert.Action.Alert>` that `ErrorAlert.show(title:message:)` produces. Use in reducer tests asserting on `state.errorAlert.alert` (§13.1). |
| `SnapshotAlertOverlay` | The `ViewModifier` that draws a synthetic alert card for snapshot tests of `.alert(_:)` states (§13.2.2). |
| `Inert<Service>` for every `AppDependencies` protocol and `Analytics.AnalyticsService` | Async methods suspend forever — defense-in-depth for snapshot tests so accidental `.task` / `.onAppear` / `.onLoad` work can't mutate state mid-render (§13.2.1). One per protocol: `InertHealthKitService`, `InertNotificationsService`, `InertSubscriptionService`, `InertExampleRepository`, `InertAnalyticsService`. |
| `Unimplemented<Service>` for every `AppDependencies` protocol and `Analytics.AnalyticsService` | Every method calls `Issue.record(_:)` to fail the active test. Use as a `withDependencies:` override when a code path should NOT touch a particular dependency (§10.5). One per protocol: `UnimplementedHealthKitService`, `UnimplementedNotificationsService`, `UnimplementedSubscriptionService`, `UnimplementedSpeciesRepository`, `UnimplementedExampleRepository`, `UnimplementedAnalyticsService`. |
| `RecordingAnalyticsProvider` | An `actor` that captures every `AnalyticsCommand` it handles, in arrival order. Wrap in a real `AnalyticsServiceImpl(providers: [recorder])` to assert exactly which events a feature emits — see §10.6 for the test pattern. |

**Rules:**

- **Test targets `import AppTesting`** alongside their `@testable import <Feature>`. The shared types resolve at the module level — no per-test redeclaration.
- **Feature-specific stubs stay in their feature's test file.** `StubHealthKitService` (a scripted `Result<Bool, StubError>`) and `StubExampleRepository` (with load/add/delete outcomes) are tied to a specific test's scenario and shouldn't be hoisted. `AppTesting` covers only the patterns that are duplicated verbatim across multiple targets.
- **When you add a new `*Service` or `*Repository` protocol to `AppDependencies` (or any new dependency in `Analytics`),** add an `Inert<Name>` and an `Unimplemented<Name>` to `AppTesting` in the same PR. Keeps the test boilerplate consistent and prevents the "everyone re-rolls their own" problem from re-appearing.
- **Don't add `.testValue` defaults to the dependency's `DependencyKey`** when a hand-rolled `AppTesting` stub already covers the use case — pick one source of truth.

## 17. Code comments and doc strings

**Don't reference Markdown files from inside Swift code, comments, or doc strings.** No `// per Features §3.7.1`, no `/// (see Stack §4)`, no `// Conventions §10.5`.

The Markdown files (Features, Stack, this file) are living planning documents — sections are renumbered as the spec evolves, files are renamed, and entire docs may eventually be deleted or merged. A code comment that points at `Stack §3.4` becomes a lie the moment that section moves to §3.5, and silently rots from there. The reader follows the citation, finds something unrelated or nothing at all, and trusts the code less.

**Apply this rule to:**
- Source files in `Sources/**/*.swift`
- Test files in `Tests/**/*.swift`
- `xcconfig`, `entitlements`, JSON catalogs, and any other repo-checked-in artifact a future contributor might read

**What to do instead:**
- **Inline the *why* in plain prose.** If a comment needs to say *why* a line exists, write the reason directly. `// 250 mL — one cup; canonical sample because HealthKit's dietaryWater requires a quantity (Pixfin's domain is count-based)` beats `// per Features §3.7.1`.
- **Cite the code, not the doc.** `// matches HealthKitServiceImpl.requestAuthorization` is durable; a section number is not.
- **For long-form rationale, link a commit or PR.** Git history doesn't get renumbered. A comment can reference a specific commit hash or PR URL when the full story matters and inlining would bloat the file.

**Where Markdown citations *are* fine:** other Markdown files. Stack can cross-reference Features; this file can reference both. Markdown is the planning layer — internal links between planning docs are expected. The rule is about *Swift* and *config* artifacts treating Markdown as load-bearing.

If you find an existing Markdown citation in code, delete it or replace it with the actual rationale on your next pass through that file. Don't add new ones.

---

## 18. Maintenance

This guide is the source of truth for TCA conventions in Pixfin. Update it whenever a convention changes — don't let the codebase drift from this document, or vice versa.

---

# Part IV: Marketing pipelines

> How the running app becomes a store listing, a website and a set of social assets: the App Store **screenshot** decks and the landing pages' screenshots (§1), the **takes** the App Preview videos are cut from and the preview itself, with the social take beside it (§2), and the **store metadata** (§3) that ships alongside them. One lane, `fastlane screenshots`, makes every App Store asset from the real app: it captures the stills with an XCUITest suite, records the preview's takes from the simulators, and renders both through the studio in `marketing/studio/`. `web_screenshots` renders the landing pages' screenshots from the same captures, and `metadata` uploads the copy with the decks and the previews. Section numbering restarts here as in every part.
>
> **What lives in the separate `RJLabs.Marketing.Pixfin` repo:** the live links and social accounts (`@pixfin.app` on both TikTok and Instagram), and the creator-outreach method - the sourcing filter, the pitch template and its style rules. That is all of it; references read **Marketing repo §N**.
>
> **English only, so far.** On 2026-10-07 the user asked to see the English end product before the other eight locales, whose assets will likely need adjusting: every lane, the studio and the copy work for all nine, and en-US alone is captured, recorded, rendered and on the site. §1's *Before the other eight locales ship* has what they need.

---

## 1. Screenshots

**The set.** Search results show the preview and screenshots 1 and 2, so those carry most of the weight: the preview shows the payoff, 1 how it works, 2 what you get from it. The frame names are what fastlane and the landing pages key on.

**The plan is screenshot 2, and the collection 3 (2026-10-07).** The set first ran Collect at 2 and the plan at 4, and the swap is the user's call, on four grounds. The preview's first seconds and screenshot 1 both show Bubbles growing, and the preview reaches the plan only at 0:15.6, which search autoplay almost never gets to, so with Collect at 2 a search result said "creature" three times and never showed what the walker gets. The en-US subtitle became *Walking Plan & Fitness Game* the same day, and screenshot 2 is where that promise is shown. The tour builds the plan and the paywall's first page sells it, so the listing now tells the story the app tells after install. And behind a hard paywall a collection grid reads as a game, which people expect to be free, where a plan reads as a fitness tool, where paying is normal. **The plan never takes screenshot 1:** a walking plan is parity (the benchmark rival sells AI walking plans), and the creature is what stops the scroll. **Collect is 3 rather than 4** because it is the retention loop and the one thing no rival has, and because 04_GrowUp shows "Tank complete!" for Bubbles, the moment the preview's poster frame shows, so at 3 it would repeat the first thing on the page. The risk taken: in October 2026 Pixfin only ranked in US search for pet terms (*fish pet* #1, *fish pets* #4, *fish tank widget* #9), so until the walking keywords rank, most searchers come for a pet and meet a chart second.

|   # | Frame          | Headline (highlight in bold)              | In the phone                                      | Zoom-out                                                                      | Water                         |
| --: | -------------- | ----------------------------------------- | ------------------------------------------------- | ----------------------------------------------------------------------------- | ----------------------------- |
|   1 | `01_Walk`      | Every walk / **grows your fish**          | Bubbles the betta's tank: sub-adult, Day 4        | The steps panel; Bubbles' sprite swims out past the phone                     | Bubbles' freshwater-drift     |
|   2 | `02_Plan`      | Walk a little more / **every week**       | The Progress tab, a plan six weeks old            | Goals met with this week's rings                                              | Quiet Pond, its tealest       |
|   3 | `03_Collect`   | Raise and collect / **32 real creatures** | The Gallery at 12 of 32                           | Three tiles as cards: the guppy, the river stingray, the river dolphin        | The Gallery's Open Water      |
|   4 | `04_GrowUp`    | From hatchling / **to fully grown**       | "Tank complete!" for Bubbles                      | The Progress tab's Your companion card, every stage dated (a second screen)   | Bubbles' water, last keyframe |
|   5 | `05_NoStreaks` | Miss a day? / **Lose nothing.**           | The tour's "Pixfin works differently" page        | Pixfin's title and "No streaks. Miss a day and lose nothing."                 | Firefly Dusk                  |
|   6 | `06_Glance`    | Your fish, / **always with you**          | Sunny the clownfish's tank                        | The home-screen widget and an Apple Watch, drawn by the app (a second screen) | Still Water                   |
|   7 | `07_Facts`     | Real animals, / **real facts**            | The moon jellyfish's encyclopedia entry and photo | A "Did you know?" fact, laid over the photograph                              | Kelp Garden                   |

**The watch deck** is one frame, `08_WatchGlance` (filed as `watch/01_Glance.png`): the real watch page, uploaded bare at 422 x 514.

**The rules the set was designed to**, from the converting sets the user gave as the brief (Strava, Brainrot and Cal AI, kept in `~/Desktop` while they last; Cal AI's `IMG_0634.PNG` is the zoom-out's reference) and the App Masters talk (YouTube `4RpS1BMJEaw`, its first 5:12: a themed background beat a plain one by 10-13%, and a feature close-up enlarged past the phone made the biggest jump, 45%; without people in the frame, the creature is the face):

- **A headline only:** two lines, at most six words in English, one phrase highlighted in gold (`#FFD45E`). No small label: nobody can read it at search size.
- **One zoom-out a screenshot, cut from a real capture**, drawn at or under its own pixels so it stays sharp. The phone draws the screen at 0.72 of its pixels, so a piece drawn pixel for pixel is 1.39 times the phone's, and overhangs it, as Cal AI's card does.
- **Every pixel inside a phone, and every zoom-out, is a capture of the app.** Outside the phone the studio adds only the app's own water, screenshots-studio's device frames (its gold iPhone bezel and its drawn iPad), the headline and the app's own creature art.
- **Dark, one appearance.** The preview's glow and bloom read best on dark water, and the star's Freshwater is pale in Light, so every capture, water and take is Dark.
- **No ratings, awards or user counts** until there are real reviews to quote (a reviews screenshot can then take slot 3), and nothing seasonal.
- **No product page tests yet:** at about 25 installs a week they would take months. Once traffic allows, test video against no video first, then screenshot 1's headline.

**Why each frame looks as it does.**

- **01_Walk:** Bubbles is the grown betta of the app icon and the preview's star. Day 4 of a first tank at 34,420 of 40,000 steps, a day's walk from grown; today's walk reads the curated week, so it shows a met goal and "Keep it up and Bubbles finishes growing tomorrow" ("tomorrow" doesn't date the capture as a weekday would). Bubbles' sprite is the biggest thing in the frame (0.92 of the iPhone canvas, centred where the phone draws the betta; on the iPad 0.66, moved 149 pt toward its head so it swims out past the device's edge).
- **02_Plan:** the phone draws no water on this tab, so the background is free to be the set's calm teal, Quiet Pond at its first keyframe; Goals met is pinned by its top, so it grows down over Your plan's header rather than into the large title.
- **03_Collect:** a collection of 14 tanks raised back to back (`AppLaunch.screenshotCollection`), 12 species from all five biomes with Bubbles' betta first and two raised twice, so the grid carries a x2 badge or two. The cards are the guppy, the river stingray and the river dolphin, a fish, a ray and a mammal: the betta's tile has text close on three sides, so a card over it either cuts into a neighbour's words or barely lifts. Each card was fitted to the en-US grid's text.
- **04_GrowUp:** frame 1's tank a day on, finished on Day 5 at 40,000 steps; the HealthKit mock holds the five days dated (`MockHealthKitService.setWalks`), so Your companion dates a stage on each day. The card covers the stats, the button and the tab bar, and grows up only into the water under the grown betta.
- **05_NoStreaks:** the tour's eleventh page, opened directly (`-uitest-onboarding-page different`) with answers seeded so the streak pair leads both cards: a genji firefly called Hotaru, and "I broke my streak and gave up". The piece is Pixfin's title over its streak line, pinned by its bottom under the card above (`Cutout.under`).
- **06_Glance:** the answer to the benchmark rival's loudest complaint, which paywalls its widget and its watch where Pixfin's one subscription includes both (Features §4). Sunny the clownfish on Day 10 of a fifteenth tank, today's walk three quarters round (`GlanceShowcaseFixture`, the one definition the tank, the widget, the watch and the watch deck all draw). The widget is lifted pixel for pixel over the tank's top row, and the watch, cut by its bezel artwork's alpha, overlaps the phone's lower right as Strava's watch does. Its second screen draws both on black, which reads as the case's edge where water would fringe it.
- **07_Facts:** the moon jellyfish, whose photograph holds up best at phone size and whose first fact lands in a dozen words. On the iPhone the fact is a second screen (the entry has to scroll the photograph away to reach it) laid over the photograph's bottom edge; on the iPad it is cut from the frame's own capture.
- **The watch deck** renders the real watch page inside a real watch point canvas on the phone (`WatchShowcaseView`), since watchOS has no XCUITest. It is cut from the **2x iPad** capture, where the 211 x 257 pt canvas lands on exactly 422 x 514 px at an integer origin; the 3x iPhone's would need resampling and sit half a pixel off. `WATCH_CANVAS_PT` in the Fastfile mirrors `WatchShowcaseView.canvas`, and the crop's size is the watch deck's in the studio's device table: keep them in step, since a mismatch mis-crops silently.

### Capturing

- **One lane, four steps.** `fastlane screenshots` makes every App Store asset from the real app. **(1)** It builds the Debug app for the simulators, into `build/takes`, for the take recorder to install. **(2)** It captures the stills: snapshot drives the `ScreenshotUITests` XCUITest suite to produce the seven **raw device screens** (01-07) plus the watch frame (08) **on each device in the Snapfile - iPhone 18 Pro Max (6.9") + iPad Pro 13-inch (M5) (13"), both on iOS 27, Apple's two required App Store sizes - in all nine shipped localizations**, each seeded to a deterministic state via a `screenshot*` launch flag (`AppLaunch.seedScreenshotStateIfRequested`); snapshot runs the suite once per device per language, writes one folder per language and prefixes each PNG with the device name, and the lane files them into `<language>/{iPhone,iPad,watch}/` and cuts the watch frame down to size. **(3)** It records the App Preview's takes on both simulators with the studio's take recorder (§2). **(4)** It renders it all through the studio into the upload set (below).
- **What a frame's test leaves beside its capture**, for the studio to cut and draw from:
  - **Regions** (`recordRegions(of:_:)`): where the elements its zoom-out is cut from sit, read by `AccessibilityID` from one snapshot of the accessibility tree (element by element cost 3 to 6 s apiece), in points with the screen's size, so the studio scales by the PNG's own pixels. Filed as `<frame>.json` beside the frame's PNG. SpriteKit draws the creature and the tree can't see into the scene, so while `screenshotPose` holds it still the scene reports where it draws it and an invisible element (`AccessibilityID.Tank.creature`) carries that frame.
  - **Second screens** (`capturePart(_:of:regions:)`): a frame whose zoom-out is another screen captures it in the same test, filed in a folder named after the frame, `<frame>/<part>.png` with its regions. In a folder, because every `NN_*.png` directly in a deck is a frame to the upload, the prune and the studio.
  - **The water** (`captureWater(_:)`): the app's own water alone, full screen with no chrome, drawn as a still by `WaterShowcaseView` from the share cards' pieces (`-uitest-screenshot-water <frame>`, `ScreenshotWater`; what each frame's water draws is `AppLaunch.screenshotWater(_:)`). Once per device per run, not per language, into `fastlane/water/<deck>/<frame>.png`. The scenes that belong to no journey come from one definition, `AmbientScene`, so a background can't drift from the screen in its phone.
  - snapshot collects only its own PNGs, so the suite writes these to `~/Library/Caches/tools.fastlane/pixfin/` through `SIMULATOR_HOST_HOME`, and `file_capture_extras!` files them once the run is done.
- **A run can be narrowed, half by half.** `test:` names frames, the stills; `take:` names takes; `device:` and `lang:` narrow everything. Each takes a comma-separated list and matches loosely - a frame by number, label, full name or test method (`05`, `NoStreaks`, `05_NoStreaks`, `testScreenshot05NoStreaks`), a take by its name, a device by deck folder or full simulator name (`iPhone`), a language by ASC code or its language half (`en` resolves `en-US`; `zh` is deliberately ambiguous and errors, since the two scripts never fall back to each other). **Naming one half's slice runs that half alone**: `fastlane screenshots test:02 lang:en-US device:iPhone` is one xcodebuild pass and a render of that frame, and `fastlane screenshots take:bubbles-day3 lang:en-US` records that take on both devices and renders the previews; naming both runs both, narrowed. `skip_preview:true` leaves out the takes and the previews, and `skip_capture:true` leaves out the build, the capture and the recording, rendering from what is on disk. The selector lists are read from the sources that own them - the frames out of `ScreenshotUITests.swift`, the languages out of the Snapfile, the takes out of the studio's `src/takes.ts` - and a name none of them knows stops the lane before it builds anything.
- **A narrowed re-run is safe for what is already on disk.** `clear_previous_screenshots` globs `<output>/*/*.png`, one level deep, while every filed frame sits two levels down, so a run overwrites what it re-captures and leaves the rest standing. That glob can never remove a frame the suite stopped capturing, so the organizer prunes those itself (`prune_retired_screenshots!`, by the whole suite rather than by the run's selection), as the studio prunes its own decks. A renamed frame once lived on beside its replacement for exactly this reason, and went to App Store Connect ahead of it.
- **Every pass runs on a freshly erased simulator, and only the lane's own simulators go down.** snapshot erases each simulator at the start of every pass (`erase_simulator(true)` in the Snapfile, about half a minute): on iOS 27 the first boot after an erase is the only one that loads XCUITest's accessibility, and every later boot times out on "Timed out waiting for AX loaded notification". snapshot writes Dark into the erased simulator (`dark_mode(true)`), the lane writes **Full Screen Apps** into an erased iPad (`FullScreenAppsOnErase`), so iPadOS draws neither a window's resize handle nor the app's name beside the date, and **dates** the status bar after snapshot's own override (`DatedStatusBar`: 09:41 on Tuesday 9 January 2007, since simctl takes a date only as an ISO 8601 time). snapshot's own shutdown is of every booted simulator; the lane narrows it to the Snapfile's two (`OwnSimulatorsShutDown`) and shuts those down when it is done. The take recorder keeps the same date and Full Screen Apps (`marketing/studio/cli/simulator.ts`) and needs no erase, since it never loads XCUITest's accessibility.
- **The language axis is App Store Connect's own locale codes**, and that does three jobs. snapshot names the output folder `locale || language`, so the ASC code (`en-US`, `de-DE`, `es-ES`, `fr-FR`, `it`, `pt-BR`, `ja`, `zh-Hans`, `zh-Hant`) makes the deck uploadable as it is; iOS falls back within a language, so `-AppleLanguages (de-DE)` resolves the `de` catalog; and the *region* comes out right, since numbers, dates and weekday names follow the region rather than the language. Don't reach for snapshot's `["lang", "locale"]` pair form: it renames the folder to e.g. `ja_JP`, which is no ASC code. A UI test drives the real app *process*, so this is the one surface that renders a locale completely (Conventions §13.2's snapshot axis can't reach eager lookups or formatters).
- **The lane deletes snapshot's language cache on the way out** (`clear_snapshot_language_cache!`, in an `ensure`). snapshot writes `language.txt` / `locale.txt` before every pass and never removes them, and the suite **appends** to `launchArguments` (`launchScreenshot`, which it has to, or the lane's language would never reach the app), so a plain Xcode run of `ScreenshotUITests` days later would otherwise launch in the last pass's language, `zh-Hant`.
- **Locale-agnostic selectors are a live constraint:** every navigation step goes through `AccessibilityID`, since a selector matching English text stops resolving in the other eight; the Gallery tab passes an explicit `fallbackIndex`.
- **fastlane needs a UTF-8 locale:** from a shell without one it stops on "invalid byte sequence in US-ASCII" (`LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8`). Xcode 27 has no Simulator app, so the simulators run headless.
- **Cost:** 9 languages x 2 devices x 8 frames = 144 captures from 18 passes of about five minutes, landing as 135 files (the iPhone's watch copy is discarded), plus the takes (§2, about ten minutes a language a device) and the render (about two and a half minutes a language): one language end to end is the better part of an hour (48 minutes for en-US in October 2026), all nine many hours. `number_of_retries(0)`, so the first failure ends the lane, keeping what it collected.

### The studio

The studio (`marketing/studio/`) renders the App Store screenshots and previews, and the landing pages' screenshots, from the captures and takes on disk: **Remotion** (4.0.532, pinned with React and TypeScript, the lockfile tracked), React rendered by its own headless Chrome to PNG stills and MP4. One engine for stills and video, frame-accurate takes, Chrome's own CJK font fallback, and Remotion Studio to preview every asset live with its props, which is what replaced the vendored Next.js editor and its hand-kept port (`compose.mjs`) the deck was made with before. A fresh checkout sets up with `npm ci` (the lanes do it), and the first render downloads the headless shell. The command line is TypeScript Node runs as it is (Node 22.18 or later), with the lanes' selectors:

```bash
npm run studio                    # stage everything on disk and open Remotion Studio (--port, --no-open pass through)
npm run render -- --lang en-US    # the decks and the previews, as the lane renders them
npm run render -- --frame preview # the previews alone; --skip-preview for everything but them
npm run record -- --lang en-US --device iPhone --take bubbles-day3   # the takes (§2)
npm run web -- --lang en-US       # the landing pages' screenshots, into the site's repo
npm run check                     # the copy, the designs, the takes, the timeline, the sound
npm run typecheck
```

```
in   fastlane/screenshots/<locale>/{iPhone,iPad,watch}/NN_Name.png   raw captures, regions and second screens beside them
     fastlane/water/<deck>/NN_Name.png                               the water behind each screenshot
     fastlane/takes/<locale>/<deck>/<take>.mp4                       the preview's takes, marks beside them (§2)
out  marketing/screenshots/<locale>/{iPhone,iPad,watch}/NN_Name.png  the screenshot decks
     marketing/previews/<locale>/<set>-01_Preview.mp4                the App Previews (IPHONE_67, IPAD_PRO_3GEN_129)
     marketing/previews/cue-sheet.txt                                the moments the previews' sound is made to (§2)
```

- **Where things live.** `cli/` is the command line (`main.ts`; `stage.ts`, `render.ts`, `record.ts`, `web.ts`, `preview.ts`, `cues.ts`, and the helpers beside them); `src/` the bundle: `designs.ts` (each frame's layout), `takes.ts`, `timeline.ts` (the preview's cut), `web.ts`, `screenshot/`, `preview/`, `web/`, and `devices/` (`DeviceFrame.tsx`, which draws the iPad body in code, and the bezel, `iphone-bezel.png`, with its measured screen opening). `devices.json` owns every deck's store size, frame and preview set, and the lanes read it there (`studio_decks`); `copy/<locale>.json` holds the store copy; `audio/` the previews' delivered sound (§2).
- **Staging.** Remotion serves its files over HTTP, so every run stages what it draws into a folder of its own (`.stage/<run>/`, ignored): a `public/` of the captures, water, art and takes, **hard-linked** (Remotion's file server refuses symlinks), and `stage.json`, every asset with its props resolved in Node, which the bundle imports through the webpack alias `@stage`. Remotion Studio and a render therefore draw exactly the same data, and a render never rewrites what a running Studio shows.
- **A design is data** (`SCREENSHOT_DESIGNS`): per device frame, its zoom-outs and its creature. A `Cutout` names the regions whose union it cuts (from the frame's capture, or a second screen's, `part`), its `grow` in points (or across and down), its `cornerRadius`, its `scale` as a share of its own pixels (1 at most, enforced), an optional `rotate`, the spot it is drawn over (`over`), how it is pinned there (`top` / `bottom` grow one way; `above` / `below` sit against the spot), `across: "screen"` for a left-aligned spot whose width follows the language, an `offset`, a ceiling it stays under (`under`, for a piece that grows up as its words wrap), and a `mask`, the app's own artwork whose alpha cuts the piece (the watch, by `watch-bezel`). A `CreatureBreakout` is the app's own sprite at its stage, centred on the creature's region, never wider than its own pixels. A frame designed ahead of its own capture names another frame's in `standIn`, which every render then notes, as the landing pages' render does too.
- **The layout.** The iPhone's phone is 0.8 of the canvas wide from 0.2 down, whole on the canvas with water under it; the iPad's device 0.78 of the width from the same 0.2, the width that draws its screen at the same 0.72 of its pixels, so pieces lift by the same 1.39. The headline is SF Heavy, white, its highlight gold, at 0.112 of the iPhone's width and, on the iPad, 5.6% of the canvas height (the phone's share of the wider canvas would set it half as large again), centred in the space above the device. **Lines never wrap:** a line wider than the canvas allows scales the whole headline down, measured from a hidden copy at full size, so no browser ever breaks inside a word.
- **Every output is checked** against its deck's store size, and each preview against App Store Connect's limits (§2), and the run fails on a miss rather than at upload. Every output deck the run touches loses the frames no capture and design produce any more. Watch frames are copied through untouched. Renders of stills are byte for byte reproducible.
- **The fit table.** Every render prints each headline's size as a share of its full size and the size each preview's captions share, which is what says whether a language's copy still reads at search size; the pictures say the rest.
- **Why the decks render to a different folder than the raws:** deliver defaults to `fastlane/screenshots`, which snapshot wipes on every run, so finals written there would be destroyed by the next capture. §3's upload stages from `marketing/screenshots/` and `marketing/previews/`.

### The copy, in nine languages

- **Store copy lives in `marketing/studio/copy/<locale>.json`, deliberately not in the app's catalogs**, which is what keeps it out of the app bundle. Each file holds the seven headlines and the preview's six captions; file names are ASC codes. A headline is at most two lines (`\n`), exactly one highlight (`**`), at most six words in English; a caption takes at most one highlight, or quotes the app's own string by catalog and key (`{ "app": "Onboarding", "key": "Onboarding.Concept.Tank.Headline" }`, resolved to the locale's language), so it stays word for word what the app says. `npm run check` reports every missing file, headline or caption, unknown key, and em or en dash (CJK `——` and German `–` excepted) at once, and nothing ever falls back to English.
- **Written straight into the files, then reviewed in a separate pass**, one reviewer a language, reading against en-US's, the app's catalogs and the renders, and measuring every line it proposed. What that pass learned: a line wider than the canvas shrinks its whole headline, and one long caption line shrinks every caption in its preview, so lines that shrank were reworded into the phrasing the language reaches for first rather than cut word by word; the 32 are species, as the Gallery counts them; and a stage is the app's own word for one.
- **No break inside a word:** display lines are `white-space: nowrap` with `word-break: keep-all`, so the copy places every break. **A full-width mark ending a line** (the tour's quoted line ends in 。 or ，in ja and zh) leaves its em box blank after its ink, which pulls a centred line left; `MARK_TRIM` in `cli/copy.ts` pulls the mark's end in by that blank (0.5 em in ja, 0.55 in zh-Hans, 0.33 in zh-Hant). The copy itself keeps such marks off its own line ends.
- **A piece that grows up as its words wrap** stays under the words above it (`Cutout.under`), drawn smaller where it must: frame 5's streak line wraps in every language but English.

### Before the other eight locales ship

Their copy is written and reviewed, and every headline was fit-checked against their captures; their captures (2026-10-03) and part of their takes are on disk, unrendered. When the user asks for them:

- **Capture and record them again:** `fastlane screenshots lang:<locale>`. Their iPad captures and takes predate Full Screen Apps and the dated status bar; de-DE's, es-ES' and pt-BR's 06_Glance predate the widget's one-line count; de-DE's 03_Collect has a bubble over the dolphin card's name; eleven of their iPhone tank takes came out late (the recorder now records such a take again itself), and it's iPad has two takes of six, pt-BR's, ja's, zh-Hans' and zh-Hant's none.
- **Look at every frame in each, the long languages above all:** the iPad's frame 2 cards are fitted to the en-US grid's headers and captions, frame 7's card is 1.25 times its fact's line (a fact over about 556 pt draws it wider than the photograph), and frame 4's card needs the title and the header row where en-US has them.
- **The landing pages:** run `fastlane web_screenshots lang:<locale>`, then drop that locale's `screenshotsFrom` (below) and rebuild and commit its pages.

### The landing pages

`fastlane web_screenshots` renders the same captures for the nine localized landing pages at rjlabs.app/apps/pixfin/, which live in the separate `RJLabs.Web.RJLabs` repo, and commits them there. **It never pushes unless asked** (`push:true`): that repo's main branch is the Netlify deploy, so a push republishes the site.

```
in   fastlane/screenshots/<locale>/iPhone/NN_Name.png
out  <web repo>/public/apps/pixfin/img/<page>/nn_name.webp
```

- **The phone alone, on transparency:** the same capture in the same gold bezel as the store deck, with no headline (the page writes its own heading beside it, in real, translatable text), no water and no zoom-out, its shadow baked in (a CSS shadow would trace the image's rectangle), as 848 x 1595 WebP (`src/web.ts`; cwebp, its alpha lossless). The studio reads which pages there are and the locale each shows from the site's own `tools/pixfin/storefronts.mjs` (`LOCALE_MAP`), and refuses to render at a size other than the one the pages declare (`SHOT_W` / `SHOT_H` in `tools/pixfin/build-pages.mjs`).
- **The pages name their screenshots in the site's `tools/pixfin/content.json`** (each tour card's `id`, `img`, title and body; a card's title is its frame's store headline on one line), and the hero's two phones by frame in `build-pages.mjs` (`01_Walk` in front, `03_Collect` behind). A renamed frame therefore needs the pages rebuilt (`node tools/pixfin/build-pages.mjs`) **and committed before the lane runs**: the lane commits only images, and its render deletes every retired frame from every page's folder, so it stops without committing while a committed page names a missing image. Checking the working tree instead would let a push deploy the deletion under the old pages.
- **A page whose own screenshots aren't made yet shows another locale's:** its `screenshotsFrom` in `content.json`, which the page builder follows. Until the user asks for the other eight, all eight show en's, under their own localized cards: the alternative was their 2.2.0 screenshots, Light and showing the water bar 3.0.0 removed, on pages that describe 3.0.0. The lane's check holds either way, since a page names whichever folder it shows, and the lane notes a folder rendered but not yet shown.

---

## 2. Takes and the App Preview

### The preview

Accepted on 2026-10-03, and made by the studio from the takes. **One timeline makes two previews**, the iPhone's (886 x 1920, `IPHONE_67`) and the iPad's (1200 x 1600, `IPAD_PRO_3GEN_129`, the same 3:4 as its takes, so no crop), each from its own device's takes, with the same captions and sound. App only: Apple's guideline 2.3.4 allows screen captures with text overlays and narration, so no people, no hands and no device frame. Full-screen captures, hard cuts, Dark, no logo card (the store shows the icon beside the video); the first frame is the payoff, and it works muted. The star is **Bubbles the betta**: the grown betta is the app icon, and its last two stage-ups are the biggest of any fish.

| Time      | On screen                                                                                          | Caption                          |
| --------- | -------------------------------------------------------------------------------------------------- | -------------------------------- |
| 0:00-1.0  | Bubbles nearly grown; the steps count from 35,000 to 40,000 and the bar fills                      | You walked.                      |
| 1.0-2.2   | The bar stops, glow and bubbles, the grown betta; "Day 5 · Mature"                                 | It grew up.                      |
| 2.2-7.2   | "Tank complete!", the celebration glow, "Your betta has fully matured.", 5 days, 40,000 steps      | none: the app says it            |
| 7.2-9.8   | Day 3, back from a walk: the count climbs, the bar stops at 20,000, a stage-up; "Day 3 · Juvenile" | A new stage every few days       |
| 9.8-12.0  | Today's ring closes, "Goal met", the loop-the-loop                                                 | Hit today's goal. It celebrates. |
| 12.0-15.6 | Three other creatures' biggest stage-ups, 1.2 s each, each in its own water                        | 32 creatures to raise            |
| 15.6-19.2 | The tour's plan page: "Your plan: 4,800 steps a day", then the line climbs to 8,000 a day          | none: the app says it            |
| 19.2-24.0 | Grown Bubbles swimming calmly in the finished tank                                                 | Walk more. Grow a companion.     |

- **The poster frame is 0:02.4**, the peak of the completion's glow: the bloom's ring round the grown betta with "Tank complete!" whole above it (`PREVIEW_POSTER_SECONDS` in `src/timeline.ts`; by 0:03.5, and at Apple's default 0:05, the glow has faded). deliver takes one time code for every preview, which suits one timeline in nine languages.
- **The three creatures** were picked from every species' ladder for the biggest change across one line: the poison frog (a beige tadpole to a black, orange and turquoise froglet, over the Amazon's flooded forest), the giant squid (a clear juvenile to the red sub-adult, over the deep sea's descent) and the genji firefly (pupa to the winged adult, among firefly dusk's fireflies). None is a fish, since Bubbles is the preview's fish, and none of their waters is Bubbles' violet.
- **The plan replaced the Gallery on 2026-10-07.** The Gallery's scroll was the flattest 3.6 s in the cut (small tiles, small type, nothing happening, and on the iPad a still), it repeated the "32 creatures to raise" beat before it and the Collect screenshot, and nothing in the video answered "will this get me walking more?". The plan does, and sets up the closing line. It is late on purpose: a walking plan is parity (the benchmark rival's AI walking plans are praised in its reviews), where the growing creature is what nobody else has, so the opening stays the creature's. The Gallery wasn't cut for being ignored: of 66 real devices that started a tank from 31 August, 55 opened it and 23 came back to it on another day, as many as came back to Settings.
- **Left out on purpose:** the widget, the Progress tab and the colour morphs (features, not moments), the paywall (prices), and the plan page's dated line (dates), which its take leaves undrawn.
- **Apple's limits**, which the studio checks on every render (deliver only warns and skips a preview that fails them): 15-30 s, the set's size, at most 30 fps, H.264 at 10-12 Mbps, a stereo AAC track (a preview with none is refused, so a silent one goes on until the sound is delivered), under 500 MB, up to three per set per locale. It autoplays muted.

### Slow motion

The simulators stall, up to about 170 ms on the iPhone and 280 ms on the iPad, so the takes are recorded with the app running **8 times slower on the iPhone and 10 times on the iPad** (`devices.json`'s `preview.timeScale`) and sped back up: a stall shorter than the factor times 33.3 ms vanishes in the conform. `-uitest-time-scale <k>` (DEBUG, under `-uitest-run`; `Sources/SharedUI/TimeScale.swift`) slows everything a take shows, in step: the reducers' timers sleep on a slowed `continuousClock`; the HealthKit mock's climbs stretch (`MockHealthKitService.slowDown(by:)`); SwiftUI's animations on each screen a take shows (`timeScaledAnimations()`, on the screen's root, never above a container, where a speed transaction removes the animations rather than slowing them); UIKit's through the window's `layer.speed` (which, like `-UIAnimationDragCoefficient`, leaves SwiftUI's at full speed, so nothing slows twice); SpriteKit through the scenes' `speed` and their update clocks; emitters, which ignore node speed, dilated one by one (lifetime times k, rates and speeds over k, accelerations over k squared); the weather's wall clock (`WeatherClock`); and the onboarding plan page's line (`OnboardingPlanDrawing.timeScale`). In Release the scale doesn't exist.

### The take recorder

`npm run record` (`marketing/studio/cli/record.ts`) films each take on the Snapfile's simulators with no hands: no XCUITest, just `simctl launch` with the take's launch values, the time scale and the locale's language and region (`VideoLocale`), under `-uitest-record-take`.

- **The clap and the marks.** The app opens on a solid magenta frame, held until it has drawn 2 s of frames steadily, and writes the moments the edit cuts on into its container as they happen on screen (`Sources/SharedUI/TakeMarks.swift`: `launch` as the clap comes down, `stageUp` with the stage, `complete`, `cheer`, `scroll`, `planLine`). The take starts on the first frame after the clap, and every mark is measured from there, so launch latency doesn't matter; on time, a mark lands within a quarter of a frame of what it marks.
- **The simulators:** booted if they aren't, Dark, Full Screen Apps on the iPad and the dated status bar (as the capture sets them), the Debug build installed, and the app launched once unfilmed after a boot (the first launch after one took about 40 s). A freshly booted simulator settles first: at least 20 s, then until the Mac's load average is down to half its cores, for up to five minutes.
- **Recording:** `devicectl device capture screen-record`, which buffers its output unless `NSUnbufferedIO=YES`; `simctl io recordVideo` when devicectl won't start within 10 s (it fell behind on the iPad). A simulator's screen takes one recording at a time, so when neither can start the recorder reboots the simulator to free it. Both carry the Dynamic Island, where the screenshots' captures leave it out. Both tag their video Display P3 over sRGB values, so the take is relabelled sRGB in BT.709's primaries rather than converted.
- **A take is recorded again**, up to five attempts, when the app stalled (a gap in the recording's own frame times longer than the factor times 33.3 ms), when the recording shows no clap, or **when its marks land off what they mark**: sometimes the first frame after the clap reaches the recording late, leaving every mark a few frames after its moment on screen (a third of the iPhone's tank takes in October 2026). The recorder checks each stage-up mark against the frame the day line takes the new stage in, in the band the screenshot suite's `dayLine` regions put it, and records again a take more than 1.5 frames off.
- **The conform:** `setpts=(PTS-STARTPTS)/k`, then 30 fps, H.264 at the simulator's own size, CRF 14: `fastlane/takes/<locale>/<deck>/<take>.mp4`, with its marks in seconds of the take beside it, `<take>.json`. Both are regenerable and ignored.

### The takes

Six entries in `TAKES` (`marketing/studio/src/takes.ts`), each a `VideoShot` with its launch values, keyed by the app's own launch keys (`npm run check` reads every key, shot and mark against the app's sources), and the mark it runs until. Every take gets `TAKE_LAUNCH` (a UI-test run, premium, recorded); all but the plan page's add `PAST_THE_TOUR` (`-uitest-complete-onboarding`), which isn't in `TAKE_LAUNCH` because the app reads a flag's presence as on, so a take can't switch one off.

| Take                     | Shot               | What it records                                                                                 |
| ------------------------ | ------------------ | ----------------------------------------------------------------------------------------------- |
| `bubbles-complete`       | `steps-completion` | Bubbles on Day 5, the walk from 35,000 to 40,000, the stage-up, "Tank complete!" and 12 s after |
| `bubbles-day3`           | `steps-goal`       | Day 3: a three-second climb across 20,000 and today's goal, the stage-up, then the cheer        |
| `stage-up-poison-frog`   | `steps-morph`      | Four-limb tadpole to froglet, in the flooded forest                                             |
| `stage-up-giant-squid`   | `steps-morph`      | Juvenile to sub-adult, in the deep sea's descent                                                |
| `stage-up-genji-firefly` | `steps-completion` | Pupa to the winged adult, in firefly dusk (`-uitest-video-journey firefly-dusk`)                |
| `onboarding-plan`        | `plan`             | The tour opened on its plan page (`-uitest-onboarding-page plan`), its line climbing to 8,000   |

- **The walk arrives at once, two seconds in** (`-uitest-video-hold 2 -uitest-video-climb 0`), and the steps bar travels to it at its own pace, the way a walk taken away from the app arrives on a return. The defaults, an 8 s hold and a 3 s eased climb, are the social take's (below).
- **`bubbles-day3` climbs, so the order is the script's:** today's walk is read afresh on every delivery while the bar waits at its line for the stage-up, so a walk delivered at once would close the ring before the bar reached 20,000. Its numbers (`AppLaunch.GoalWalk`) place 20,000 at three tenths of the climb and today's goal at five sixths, and the goal, 7,900 from a dated week, is the least that keeps the line under the bar saying "today", then "tomorrow", never a weekday. It is the one take with the cheer on (`VideoShot.cheersDailyWalk`), since the others read the curated week, whose today is met from the start.
- **The stage-up takes walk on past their line**, to within a day's goal of the next, so the line under the bar says "tomorrow" rather than naming a weekday. The completions need nothing of the kind: crossing the last line ends the line under the bar.
- **The plan page reads Bubbles' week:** the seed (`AppLaunch.seedPlanTake`) writes the tour's answers for Bubbles in freshwater-drift and dates seven evenings of walking averaging 4,300, so the plan is 4,800, the one 02_Plan's Progress tab starts from, and the mock reads that week rather than the curated history. A tour opened straight onto its plan page reads the week on load, as the loader before it would have (DEBUG only).
- **The line waits for the take and runs on its clock:** the drawing reads the time since it started divided by the time scale (`OnboardingPlanDrawing.timeScale`), which on the wall clock would have climbed at full speed behind the clap, and in the take it starts `VideoShot.planLineHold` (2 s) after the clap comes down, writing `planLine`. The take leaves the words under the chart undrawn (`OnboardingPlanLine.showsWords`), since they name a date; they keep their place, so the card is as it always looks before they fade in.
- **The Gallery's scroll is still in the app** (`VideoShot.galleryScroll`, `View.scrollsByItself`, the `scroll` mark), though no take records it since the plan replaced it in the cut.

### The cut

The timeline is data (`src/timeline.ts`): each shot's take, where it starts in the preview and the moment of its take it starts from (a mark, moved by an offset), and each caption's cue; `cli/preview.ts` resolves it against each take's marks, device by device and locale by locale, so nothing in it holds for one recording only. The opening starts a second before the stage-up, so the bar travels to 40,000 under the first frame; each creature's 1.2 s starts 0.2 s before its stage-up; the plan page starts half a second before its line climbs, so the line reaches 8,000 at 17.6 and the finished chart holds for a second before the cut (starting it 1.9 s early, to cut before the dated words, left two seconds of empty chart); the end plays `bubbles-complete` again from seven seconds after it completed. Today's ring closing has no mark, so it is a third of a second before the cheer (`GOAL_MET`, measured frame by frame).

- **The captions** (`src/preview/Captions.tsx`) take the headline's type, white with the gold highlight, over a soft wide shadow, since they sit over moving water. Each screen has one band clear of the app's words and the creature (`CAPTION_LAYOUTS`: under the day line and above the tallest creature on the growing tank, under the finished screen's subtitle and above the grown betta on the finished one). One size fits every caption of a preview, the largest at which all fit their band (86 px on the iPhone and 96 on the iPad in English). A caption pops in over five frames and fades over four only where it leaves on its own.
- **The encode:** H.264 High at level 4.0, yuv420p, a constant 30 fps, x264 `slow` at a constant 11 Mbps (`nal-hrd=cbr`, which pads calm stretches with filler: asked for 11.8 and held to 12 as a one-pass target, x264 spent less than it was given and landed at 9.5 once the still plan page replaced the Gallery), a stereo AAC track at 256 kbps and 48 kHz. **The transfer is tagged sRGB's**, as the takes' and the screenshots' are: tagged BT.709, a colour-managed player would draw every mid-tone lighter than the app does (zscale is told sRGB on both sides, which converts nothing). **Each shot plays from a 4:4:4 clip** cut out of its take at staging (`cutClip`), since Remotion's compositor decodes 4:2:0 H.264 about 2.5 levels dark, and `toneMapped={false}` changed nothing. Renders of the previews aren't bit-exact, which no longer matters for the bitrate check: the constant rate lands near 11.1 Mbps whatever the footage.

### The previews' sound

The sound is the user's to make and deliver; nothing generates or fetches it. **The slot is `marketing/studio/audio/`**, tracked in git since nothing regenerates it: the one delivered track alone there, under any name and in any form ffmpeg decodes. It is decoded once at staging to a 24-bit WAV and laid under both previews from their first frame; until one is delivered, the previews carry a silent stereo track.

- **What a track has to be, and why:** stereo, at 44.1 kHz or more, and 24 s to within a frame, since every moment on the cue sheet is timed from its first sample and a track made to another cut comes out the wrong length. The rendered preview must carry it, its loudest sample within 3 dB of the track's, or digital silence where none is delivered. Two files in the slot are an error, not a guess at the newer.
- **The cue sheet** (`marketing/previews/cue-sheet.txt`, `cli/cues.ts`), written with every render of the previews, lists every moment the cut shows - each cut, every marked moment inside its shot, today's ring closing and the end - with the app's own sound for each kind of mark (`PREVIEW_MARK_SOUNDS`), in seconds, frames and bars and beats at 100 BPM, the app's own 100 steps a minute (the plan's sections change on bar lines). It is resolved from every preview the takes on disk make, whatever a render's selection, since one track carries them all. A moment that lands on different frames in different previews gets one time three quarters of the way from the earliest to the latest: a sound before its picture is noticed sooner than one after it (from about 45 ms early against 125 ms late, ITU-R BT.1359). Its header asks for a stereo WAV at 48 kHz, 24.000 s (1,152,000 samples), about -16 LUFS integrated with its true peak at or under -1 dBTP.
- **The plan the sound is made to**, as of 2026-10-03:
  - **The app's own sound effects on each event:** `stage-up.m4a` at 1.0 and 8.5, and 0.2 s into each creature's 1.2 s (12.2, 13.4, 14.6); `tank-complete.m4a` as "Tank complete!" comes in, about 2.2; `reaction-loop.m4a` on the loop, about 10.1 (`Sources/AudioServices/Resources/Audio`; the cue sheet has the exact times).
  - **Hook, 0:00-7.2:** the main melody from the first beat, kalimba and marimba over a soft pad, lifting at the completion.
  - **Walk, 7.2-12.0:** a soft kick on every beat like footsteps, shaker, round bass.
  - **Collection, 12.0-19.2:** brighter and fuller, glockenspiel accents, gently building.
  - **Resolve, 19.2-24.0:** the home chord, a bell fading to silence by 24.0.
  - **The whole track:** instrumental, cozy, warm, hopeful, playful, acoustic, 100 BPM, major key; no vocals, EDM drops, trap hi-hats, trailer hits or minor keys.

### The social take

The official account's second TikTok - *"getting my steps in"*, a ride on a pink river dolphin - is otherwise generated footage; the app appears in one take, recorded **by hand on a real device**, at real speed, which `VideoUITests` documents and can drive. It stays outside the recorder on purpose: the recorder records every take in `TAKES` on every `fastlane screenshots` run, and a social take there would cost each run a recording the App Store never uses. If the TikTok is ever made again, the recorder could film it (an entry with the shot below, kept out of the lane's run).

| Shot               | Star                              | Before the climb                                       | On camera                                                                          |
| ------------------ | --------------------------------- | ------------------------------------------------------ | ---------------------------------------------------------------------------------- |
| `steps-completion` | river dolphin, "Pinky"            | a sub-adult · steps 33,333 / 40,000                    | steps climb to 40,000 → the dolphin matures, tank complete - 5 days · 40,000 steps |
| `steps-morph`      | any species (goldfish by default) | a quarter segment short of the last line before mature | steps climb across the line → the creature morphs one stage                        |

- **One take, two shots.** The Marketing repo's `bin/phone-composite` tracks the dark screen of a generated phone plate and places the first part of the recording on it, frame by frame - the steps bar filling and the bloom starting - so the take is the whole device screen at native resolution: no zoom, no crop, no caption burned in. The celebration card that follows runs full-frame and closes the video.
- **No tap: the steps climb on camera.** The seed holds for 8 s after launch, then counts up over 3 s, eased at both ends (`-uitest-video-hold`, `-uitest-video-climb`). `steps-completion` starts halfway through the last growth segment, so the climb crosses exactly one line and its last step matures the creature and completes the tank by itself. No shot starts with a full bar, which would complete the tank before the take began: the seed clamps `-uitest-video-steps` below the target, and below the last line before mature on `steps-morph`.
- **The river dolphin on tank #1:** Amazon is premium, and the video's DOLPHIN offer code (a month of Premium) closes that gap for a viewer. `-uitest-video-species river-dolphin` names the star, and `VideoShot.creatureName(for:)` names it on the card ("Pinky").
- **Recording one by hand.** The test's doc comment carries a copy-pasteable launch-argument block for Xcode's Edit Scheme → Run → Arguments, one argument a row; run on the device, start iOS screen recording once the tank is up (the climb starts 8 s after launch), and save the take to the Marketing repo's `clips/` folder, which its `.gitignore` keeps local. **Remove the arguments when you're done:** `-uitest-run` wipes persisted state on every launch. Debug installs under the `.dev` bundle id, so a seeded run never touches real tank data.
- **Language and region both, and English stated:** `-AppleLanguages (ja)` picks the catalog, but numbers, dates and weekdays follow the region (`-AppleLocale ja_JP`), and omitting the rows leaves the device's own (the first full device recording of an earlier reel shipped with Lithuanian number grouping). `VideoLocale` owns each locale's pair (Simplified Chinese takes `zh_SG`, since China mainland is outside App Store availability; Portuguese `pt_BR`), and `recordingLocale` in `VideoUITests` sets both at once. The parentheses on `-AppleLanguages` are load-bearing: the value must be a plist array.
- **Two seeding traps:** `lifetimeTanksStarted` is seeded to **2**, since a first-ever completion with three active days asks for a review, whose dialog would sit over the bloom; and `startedAt` is back-dated four days, so the card archives a believable "5 days" rather than "1 day". **The take passes `premiumEntitlement`, and the flag is what matters**: it swaps in the lifetime subscription mock before any dependency resolves, where seeding the value alone would be overwritten by the launch reconcile. Recorded audio is silent by design (ambient audio is off under `uiTestRun`); sound goes on in the edit. Today's walk under the bar reads the curated week, so its count stays put while the bar climbs: frame the composite on the bar.

---

## 3. App Store metadata (`fastlane/metadata/`)

The store copy is checked in beside the code, one folder per locale, and uploaded by the `metadata` lane. **Folder names are App Store Connect's own locale codes** - `en-US`, `de-DE`, `es-ES`, `fr-FR`, `it`, `pt-BR`, `ja`, `zh-Hans`, `zh-Hant`, some regioned and some not, exactly as Apple names them. They are the same codes the screenshot lane files its decks under (§1), and **that pairing is the point**: a locale's decks live in `marketing/screenshots/<locale>/` and its previews in `marketing/previews/<locale>/` (§1), and its copy in `fastlane/metadata/<locale>/`, so none can ship without the others being obviously absent. Staging reads all three, and errors by name - *"No iPhone deck for ja"*, *"No IPHONE_67 preview for ja's iPhone"*, *"No metadata for ja"* - before anything is uploaded.

**Seven files per locale, all nine locales complete** (audited 2026-10-07 - every field inside its App Store limit; the marketing URL added 2026-09-01, the promotional text removed 2026-10-07):

| File                   | App Store field  | Limit |                                 Longest locale on disk |
| ---------------------- | ---------------- | ----: | -----------------------------------------------------: |
| `name.txt`             | App name         |    30 |                         30 (`es-ES`, `fr-FR`, `pt-BR`) |
| `subtitle.txt`         | Subtitle         |    30 |                                              30 (`it`) |
| `keywords.txt`         | Keyword field    |   100 |                                          100 (`en-US`) |
| `description.txt`      | Description      |  4000 |                                         1129 (`fr-FR`) |
| `release_notes.txt`    | What's New       |  4000 |                                          632 (`fr-FR`) |
| `support_url.txt`      | Support URL      |     - |            `https://rjlabs.app/pixfin/v2/support.html` |
| `marketing_url.txt`    | Marketing URL    |     - | `https://rjlabs.app/apps/pixfin/`, a page per language |

**Promotional text is not kept here, and deleting its files did not clear it.** deliver leaves alone any field it has no file for, and it skips an empty value rather than blanking the field (`next unless value.to_s.length > 0` in its `upload_metadata.rb`), so no lane run can clear or change it. App Store Connect keeps whatever promotional text a version already holds, including what a new version copies from the one before, and it is edited or cleared there, by hand.

Limits are **characters, not bytes**, which matters for the three CJK locales: `zh-Hans` keywords measure 236 bytes but 98 characters, `zh-Hant` 99 bytes but 41, and `ja` 201 bytes but 79. Count with `len()` on the decoded string, never `wc -c`.

**The ranked fields are localized per market, not translated from English.** Name, subtitle and keyword field are the three surfaces the App Store actually indexes, and each locale carries its own — `Pixfin: Fish Tank Pet Tracker` in `en-US`, `Pixfin: Aquarium-Haustier` in `de-DE`, `Pixfin: 水槽ペット育成` in `ja`, and so on, with a subtitle and a 100-character keyword field written for that market rather than machine-translated. The CJK locales run visibly shorter (a 14-character `zh-Hans` name against 29 in English) because the same meaning fits in fewer characters, not because they are unfinished. The App Store indexes name + subtitle + keyword field as **one pool** and recombines tokens into phrases, so a token repeated across the three is wasted pool — dedupe within a locale before adding anything.

**The description is not indexed** (unlike Google Play), so it is conversion copy only and needs no keyword research to localize — which is why all nine descriptions exist while keyword work is the part that needs a per-market difficulty sweep.

**The web links are per version, so they name the pages that version's build reads.** The Support URL is a field of each version's listing, and every description ends on the Terms of Use and Privacy Policy links Apple asks a subscription app to carry. From 3.0.0 all three point at `/pixfin/v2/`, the pages written for the build that removed water logging (Features §3.17); a listing uploaded before keeps the unversioned support page and the frozen English legal pages, which still describe water logging, as they should for that build. Moving them is an edit to `support_url.txt` and the last two lines of `description.txt` in every locale, made in the same change that bumps `LegalDocument.baseURL`. **One link is not in these files**: the Privacy Policy URL in App Store Connect's App Information is set for the app rather than per version, so it is moved by hand when the version reading the new pages is released.

**No non-localized `deliver` files are checked in** - there is no `copyright.txt`, `primary_category.txt`, `secondary_category.txt`, `privacy_url.txt` or `review_information/`. `upload_to_app_store` only writes fields it is handed, so those stay whatever App Store Connect holds; adding one of those files would start overwriting a field the lane currently leaves alone.

**The `metadata` lane uploads the copy, the decks and the App Previews together**, against the `MARKETING_VERSION` in `Shared.xcconfig` - the same xcconfig every target builds against, so the lane can never target a version the binary isn't (`beta` owns `CURRENT_PROJECT_VERSION` in that file; this lane only reads `MARKETING_VERSION`, so the two never contend).

```bash
fastlane metadata                       # every locale: text, all three decks and both previews
fastlane metadata lang:en-US            # one locale - do this first
fastlane metadata lang:en-US stage_only:true  # stage it, say what deliver would upload, stop
fastlane metadata skip_screenshots:true # copy only, the fast path: no screenshots, no previews
fastlane metadata fields:release_notes,description  # only those two fields
fastlane metadata force:false           # confirm deliver's HTML preview before uploading
```

Five things about it are load-bearing. **It stages before it purges**, so a missing deck or preview, a wrong-sized frame, or a deck whose frames don't match the screenshot suite - a retired frame still on disk, or one missing - fails before App Store Connect is emptied for an upload that can't run or would put the wrong set back. **It sets `skip_binary_upload`** - binaries are `beta`'s job, and without it deliver hunts for an `.ipa` and fails. **It uses deliver's sync path** (`sync_screenshots`, gated behind `FASTLANE_ENABLE_BETA_DELIVER_SYNC_SCREENSHOTS`, which the lane sets itself so the option can't silently do nothing) rather than delete-then-upload: the default path re-uploads the entire set whenever its MD5 verification is unhappy, which App Store Connect provokes by not always populating `source_file_checksum` promptly - that put 2 watch frames up as 4 and each 7-frame device deck up as 14, silently truncated to ASC's per-set limit of 10. The sync path diffs on `<locale>/<filename>/<checksum>` instead, so a re-run is a no-op. **That sync path must never run with `skip_screenshots`, and the lane forces it off when it does** - `skip_screenshots` makes deliver's `collect_screenshots` return `[]`, but its runner picks the sync branch on `sync_screenshots` alone, and only the legacy branch that choice bypasses carries the `return if options[:skip_screenshots]` guard; `SyncScreenshots#sync` has none, so it diffs an empty local set against the remote one and deletes every frame. Measured on 2.0.1: a `skip_screenshots:true` run removed all 144 uploaded frames across the nine locales and uploaded nothing in their place. Recovery is a plain `fastlane metadata`, since the composed decks on disk are the source of truth - but the guard is what stops the combination being reachable at all. And **nothing here submits**: `submit_for_review: false`, review submission stays a deliberate act in App Store Connect.

**The App Previews go up the way the screenshots do.** Staging links each locale's two previews from `marketing/previews/<locale>/` into a folder per locale (`app_previews_path`), the cue sheet at the root staying behind, since deliver's preview upload (`SyncAppPreviews`) reads every folder under that path as a locale and every video in one, and files each under the App Store Connect set its name carries (`IPHONE_67`, `IPAD_PRO_3GEN_129`). Each preview is checked first with deliver's own tests - its set, its size for that set, 15 to 30 s, under 500 MB - since deliver only warns about one it would skip and uploads the rest. deliver skips a preview whose checksum is already up but puts a changed one up beside the old, so the purge that empties the screenshot sets before an upload empties the preview sets too. `skip_screenshots:true` leaves the previews out as well: deliver uploads whatever `app_previews_path` names, whatever `skip_screenshots` says, so the lane doesn't name it. **The poster frame** is the studio's `PREVIEW_POSTER_SECONDS` (2.4 s, the peak of the completion's glow), read from `marketing/studio/src/timeline.ts` and handed to deliver's `preview_frame_time_code` as hours, minutes, seconds and hundredths, `00:00:02:40`: App Store Connect documents no format for the field, and deliver's own word is hundredths.

**`stage_only:true` is the dry run, and touches App Store Connect not at all.** It stages everything as above, reads the staged tree with deliver's own loaders - each screenshot's display type from its pixel size, each preview's set from its name with its size and length - says what deliver would upload and the paths and the poster's time code it would be handed, and leaves the tree in a temporary folder it names, for a look before the real thing.

`fastlane listing` chains the whole store listing end to end - `screenshots` (capture, takes, render) → `web_screenshots` (the landing pages, §1; a warning rather than an error on a machine with no web checkout) → `metadata`. Only `lang:` is forwarded, deliberately: `device:`, `test:` and `take:` narrow the capture and the render but cannot narrow the upload, and `metadata` needs all three decks and both previews present for every locale it touches, so a narrowed run would either fail while staging or upload a fresh iPhone deck beside a stale iPad one. `push:` goes to `web_screenshots` alone, and stays off unless asked for.

**Re-run the audit after editing copy.** The limits above are the ones App Store Connect rejects on, and a `deliver` failure surfaces them one locale at a time:

```bash
python3 -c "
import glob, os
LIM = {'name':30,'subtitle':30,'keywords':100,'description':4000,'release_notes':4000}
bad = 0
for p in sorted(glob.glob('fastlane/metadata/*/*.txt')):
    lim = LIM.get(os.path.basename(p)[:-4])
    if not lim: continue
    n = len(open(p, encoding='utf-8').read().strip())
    if n > lim: print(f'OVER {p}: {n}/{lim}'); bad += 1
print(f'{bad} field(s) over limit')
"
```
