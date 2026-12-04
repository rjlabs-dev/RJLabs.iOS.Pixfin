# Pixfin - Part II: Stack

> Technical stack. Full detail, moved out of README.md so it is not loaded into every conversation. Section numbers are unchanged, so "Stack §N" references still resolve here.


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
│   ├── ProgressionFeature         // steps → growth rules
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
| `newTankDraft` | `NewTankDraft?` | `.fileStorage` (App Group), declared once for both configurations and never CloudKit-mirrored: one device's unfinished choice, not progress. The tank chosen and named in the new-tank flow and stopped at the hard paywall's naming confirm (species, journey, name, colour morph); every paywall that can start a tank opens on it and a purchase starts it. Written by `TankNavigationStackFeature` at the gate (through `TankFeature.State.reduce(newTankDraft:)`), cleared by every tank `TankFeature` begins (Features §3.16). |
| `tankMemories` | `[TankMemory]` | `.fileStorage` (App Group); RELEASE wraps it in `.cloudKitElementMirroredFileStorage` (collection `tankMemories`, one `MirroredElement` record per memory, like `galleryRecords`): every memory kept from every tank, one per day per tank (the calendar day of `createdAt`), metadata only (Features §3.15.2); the photos are files beside it, with their own iCloud copy (§5.5). Written by `TankMemoryFeature`, and by `CloudSyncFeature`'s launch reconcile, which unions the cloud's memories in by id and keeps one per tank per day: a later memory from another device takes the day's place (it was replaced there) and the photo of the one it displaced is removed (`TankMemory` array `merging(cloud:)`). |
| `gallerySegment` | `GallerySegment` | `.appStorage`, declared once for both configurations, device-local: the Gallery tab's segment, `collection` (default) or `memories`, as the reader last left it (Features §3.9). |
| `firstTankStarted` | `Bool` | **The Keychain** (`.keychainFlag("firstTankStarted")`, `KeychainFlagKey` over the `Keychain` dependency: a synchronizable generic-password item, service `app.rjlabs.pixfin`, account `firstTankStarted`, readable after first unlock), declared once for both configurations. Whether this person ever started a tank, so a reinstall does not get the free first tank again: the Keychain outlives deleting the app, and with iCloud Keychain on follows the Apple ID. Set by every tank `TankFeature` begins, by `AppLaunch` for an install that started one before the flag existed, and by `CloudSyncFeature` when the restore brings a count back; never copied into `lifetimeTanksStarted`, which the restore fills only while it is 0. Development builds use a file in the App Group container instead of the real Keychain (`MockKeychain`, so deleting a dev build forgets it); tests and previews get an in-memory store per test (`InMemoryKeychain`). |
| `secondTankStarted` | `Bool` | **The Keychain**, beside `firstTankStarted` (account `secondTankStarted`, the same item kind), declared once for both configurations (2026-11-30). Whether this person ever started a second tank, so a reinstall does not get the second free tank again: the two flags together count the free tanks spent (`PremiumGate.tanksStartedEver`). Set by every tank `TankFeature` begins past the first, by `AppLaunch` for an install whose count was already two or more, and by `CloudSyncFeature` when the restore brings back a count above one. Same development and test stores as `firstTankStarted`. |

**Nothing past the gate reads the entitlement to lock anything.** `PremiumGate`
(`Models`) holds the gate's policy - `hasRunningTank` (grace: an unfinished tank is
let past to be finished), `isFreeTankDue` (no running tank and fewer than
`freeTankCount` = 2 tanks started, by the larger of `lifetimeTanksStarted` and the Keychain
records `firstTankStarted` / `secondTankStarted`: the free tanks need no StoreKit answer, so
the gate lets them through without waiting for it; the first tank free since 2026-11-20, its
Keychain record since 2026-11-24, the second tank and its record since 2026-11-30; it was
`isFirstTankDue` before) and `allowsNewTank` (starting a tank is a premium act, but for the
free tanks) - and `TankNavigationStackFeature.State.evaluateHardGate` applies it, in
one place. Since 2026-11-24 the new-tank flow opens for everybody and the door is its
naming confirm (`gateNamedTank`), which keeps the named tank (`newTankDraft`) and asks
the gate; a `launch_gate` evaluation shuts it only while a tank is kept. At the tour's end it also owes the tour's hand-off (`tourHandOff`, the
companion's tank, paid or not), paid by `AppFeature` once the launch restore answers.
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
HealthKitClient        // reads steps - nothing else, and nothing is written.
NotificationsClient    // schedules milestone alerts
StoreKitClient         // subscription transactions, entitlement checks
CloudSyncService        // CloudKit sync coordinator
HapticsClient          // milestone celebrations
AmbientAudioService    // per-journey ambient soundscape (AVAudioEngine, gapless loop) — in the AudioServices target, NOT AppDependencies
SoundEffectService     // creature reaction / stage-up one-shots — also in AudioServices
DiverVoiceService      // reads the diving buddy's lines aloud (AVSpeechSynthesizer, `.ambient` session) when `diverVoiceEnabled` is on (Features §3.7.4 Pixfin's voice). In AppDependencies, not AudioServices: it bundles nothing, and `DiverLineView` (Diver target) calls it from the line's reveal task, the one view-driven effect, because every host of a line (tank, tour pages) would otherwise have to send actions for it. iOS speaks; the watch gets a silent value. Inert/Unimplemented in AppTesting.
AnalyticsClient        // privacy-respecting events
WidgetInfoService      // reads WidgetCenter.getCurrentConfigurations for widget-adoption analytics (§7)
MailComposeService     // wraps MFMailComposeViewController for in-app feedback (Features §3.20); falls back to a mailto: link
ApplicationStateService // reads UIApplication.applicationState live - the analytics background-delivery gate (§11) is its one consumer
ProtectedDataService   // protectedDataDidBecomeAvailableNotification as a stream - HealthSync asks for steps access again on unlock after a locked-store read (Features §3.3)
LocationService        // When In Use authorization, plus one approximate fix for weather after permission. Only the tour's weather page, the weather switch and Location row in Settings, and the diving buddy's *Turn on weather* button on the tank may prompt; no Always/background/continuous updates. iOS only. The mock (which honours denied permissions, the weather fixture argument and DEBUG Settings' "Simulated location") is the live value only in a DEBUG build on the simulator: a DEBUG build on a device uses the real `LocationServiceImpl`. HealthKitClient and NotificationsClient follow the same rule: their mocks are the live value only on the simulator.
MemoryPhotoRepository  // the tank memories' photo files (save, loadThumbnail, loadPhoto, remove, sync), HEIC in the App Group container with a copy in iCloud (§5.5). Live (`MemoryPhotoRepositoryImpl`, over `MemoryPhotoCloud`: `CloudKitMemoryPhotoCloud` in RELEASE, `NoopMemoryPhotoCloud` in DEBUG), an in-memory store as the preview and test values, Inert/Unimplemented in AppTesting.
CameraAccessService    // whether the camera can take a memory's photo: granted, denied (refused or restricted) or unavailable (no camera); asks only while access was never answered. Inert/Unimplemented in AppTesting, `FixedCameraAccessService` for previews and tests.
WeatherService         // WeatherKit current/hourly/daily weather and Apple attribution, mapped into TankForecast (Models), never platform types in features. iOS only; DEBUG condition/time fixtures; Inert/Unimplemented implementations in AppTesting. Forecast cache is Tank state, memory only, with a 30-minute freshness boundary (Features §3.15.1).
```

`WatchSyncService` (§2.5) and the by-id snapshot stores `WatchSnapshotStore` / `WidgetSnapshotStore` (§7) round out the App-Group/WCSession surface; the latter two are plain static stores, not `@Dependency` clients. Not every `@Dependency` is a side-effect client: `AppInfo` is a pure value provider — app version + OS + a friendly-mapped device model + locale — feeding the in-app feedback diagnostics footer (Features §3.20).

The `HealthKitClient` permission request lives in onboarding (Features §3.10), not in `HealthSyncFeature`'s launch coordinator: its `.start` only probes already-decided access and never presents a sheet (Features §3.3).

All live under `AppDependencies/` with `Live`, `Preview`, and `Test` implementations colocated per file — except the audio services (`AmbientAudioService`, `SoundEffectService`), which live in the leaf `AudioServices` target alongside their bundled loops so the watch / widget / complication (which link `AppDependencies` but never play audio) don't carry them.

**`HealthKitService.swift` is `#if os(iOS)`-guarded, and the guard is an upload requirement rather than a tidiness one.** Every target that links `AppDependencies` links the whole of it, so the watch app compiled in a HealthKit reference it can never use — the phone is the source of truth and the wrist renders a synced snapshot (§2.5), so the watch holds no HealthKit entitlement and can never present the permission sheet. **App Store validation rejects the upload for that anyway** (ITMS-90683), because the check fires on a bundle's binary *referencing* the API rather than on the entitlement or on runtime behaviour, and it demands `NSHealthShareUsageDescription` + `NSHealthUpdateUsageDescription` on any bundle that does. Measured on build 2.0.0(2): the linker dead-strips the reference out of the iOS widget, which validated clean, and **does not** strip it out of the watch app, which failed. That measurement predates `DEAD_CODE_STRIPPING = YES`, which `Shared.xcconfig` now sets for every target, so it may no longer describe what either binary keeps. **The guard does not depend on it.** Whether code a target never calls survives stripping depends on what else points at it: Swift keeps its protocol conformance records through stripping, and each record keeps the code it points at alive. An upload should not pass or fail on what the linker happens to drop. Guarding the file compiles it out of watchOS entirely and costs the watch nothing — nothing in `WatchUI` or `WatchComplications` names `healthKitService`. **The guard must be `#if os(iOS)`, never `#if canImport(HealthKit)`** — HealthKit *is* available on watchOS, so the capability check compiles the file straight back into the watch, the identical trap `ParticleEmitterFactory` records for SpriteKit (§3.1.1). The alternative fix — re-adding the two usage strings to the watch target — ships a permission prompt for a sheet that cannot exist, which is what moving them onto the app target set out to remove; **the two strings are deliberately app-target-only** (`App/Configs/{Debug,Release}.xcconfig`) and must not go back into `Shared.xcconfig`, which the widget and watch configs both `#include`.

### 2.5 Watch ↔ phone connectivity (`WatchConnectivity`)

App Group containers do **not** cross the phone⇄watch device boundary, so the watch can't read the `@Shared` slices above — it mirrors them over a live link. The watch is therefore a **remote control + glance**, and the **phone is the source of truth**.

- **`WatchSyncService`** (`AppDependencies`, both devices) wraps `WCSession`. Phone→watch is `updateApplicationContext` (latest-wins, battery-friendly, survives backgrounding). Watch→phone is `sendMessage` when reachable, falling back to `transferUserInfo` (a queued, guaranteed-delivery transfer) when not. It exposes an `events()` `AsyncStream` and is `#if canImport(WatchConnectivity)`-guarded so non-watch builds still compile.
- **`WatchTankSnapshot`** (`Models`) is the phone→watch contract - and the iOS widget's view-model too (§7). It **embeds the `Tank`** plus the phone-computed counters the glance surfaces can't derive themselves, and both surfaces compute the steps bar and the growth stage through the same pure `ProgressionBudgets` rules the phone uses - no duplicated progression logic. The per-tank step count rides along as `currentLifetimeSteps`; other phone-computed fields are `dayNumber`, today's walk (`dailyWalk`) and the gallery/days counts. Built once via the shared `WatchTankSnapshot.make` factory, which projects the walk onto the day it builds for: none without a running tank, and past midnight no steps yet against the last goal read. The walk is optional on the wire, so a snapshot from an older build reads with none. **A completed tank's archived total** rides along as `completedTankSteps` (2026-11-25, `GalleryRecord.totalSteps`, filled by `WatchSyncFeature` from the gallery, only for a completed tank, optional on the wire like the walk): `tankStepDelta` keeps rising with every step walked after a tank finished, so the widget's bar label reads `tankStepsWalked`, which stops at the archive. **Two retired keys were removed from the wire**, and removing a key is safe where renaming one is not: the decoder never required them, so a snapshot cached by an older build still reads and one written now simply carries neither.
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

**The tank is not the only view that can draw it**, so both mechanics live in two `TankScene` helpers rather than inline: `mountElectricAura` (the emitter, its `targetNode` and its place in front of the creature) and `electricAuraField(around:)` (the field). `CreatureShowcaseView`, which draws the creatures on onboarding's naming, meet and commit pages and in page one's drawn tank, mounts and sizes an aura with the same two, so a crackling creature drawn there cannot drift from the tank's. The old tour's third page, `depth`, drew the eel through it until the eel gave its place to a dolphin, and that page has since gone (Features §3.10).

**The creature carousel draws it too (the tour's companion page and the new-tank gate's paywall, Features §3.10 and §3.16), and that is why the decisions live in `SharedUI`.** The carousel's target is a leaf that depends on no feature target, so it cannot link `CreatureSimulation`; who crackles and how far the field reaches are `ElectricAura.emits(species:)` and `ElectricAura.field(around:)`, beside the emitter, and `TankScene`'s two helpers forward to them. The carousel draws its creatures as SwiftUI images rather than sprite nodes, so its crackle is a transparent `SpriteView` laid over the eel's sprite and sized to the field around the sprite as drawn. The field is wider than a carousel cell - the reach is a fraction of a long animal's length - so the cell's rounded edge cuts it, as a tank's glass cuts everything else in the water.

**Reduce Motion keeps the cue and drops the flicker**, which is a stronger requirement than the usual vection argument — a fast crackle is a flashing light, and this one is permanent rather than a one-shot flourish. Suppressing it outright would erase how the species is recognised, so what changes is the *rate of change*: about a third as many sparks are born per second, each lives three times as long and drifts a quarter as fast, and each fades in and out instead of snapping on. Roughly as many are on screen at any instant; far fewer are appearing or vanishing. **Do not "simplify" that into emptying the layer** — birth rate times lifetime is the number that must not collapse, and a test asserts it.

*(The eel's own art has not shipped, so until it does the sparks crackle around the `bolt.fill` placeholder — which is the same glyph, and reads as redundant. It resolves itself when the Amazon sprites land; it is not a reason to hold the effect.)*

**Every ambient layer is drawn at one standard: the same density and the same pace in every journey, at every point of it.** A full tank's water is a fresh tank's water; progress is carried by the creature, the scenery and the hue, never by the particles. The standard is `blackwater-night` as it stood on its first stage, chosen by eye as the calmest scene in the catalog: `TankParticleDriver.standardCoverage`, 0.005184 of the screen, and `standardSpeed`, a 30 pt/s peak. The coverage is the old density floor, 0.0064, under that journey's 0.81 correction for its bright eye pairs on near-black water - folded into the standard rather than left on the journey, so no journey trims anything and every other scene carries 19% less ink than its old first stage did.

**It replaced two ramps, and the reasons they went are the point.** Density ran from 0.0064 of the screen on a fresh tank to 0.0276 on a full one, pace from 30 to 150 pt/s, and a leftward current strengthened beside them, so every tank grew four times busier and five times faster as it was walked. Before the ramps, journeys authored their own speed and intensity, which predicted nothing you could see: a per-kind base speed spanning 10x multiplied by a per-journey speed spanning 4.7x, both swamped by the current. One standard is uniform in both directions - across journeys, and across a journey. `river-storm`'s rain is the one layer off it (below).

**The tick scales the kind's whole motion profile, not just its launch speed** — `particleSpeed`, `particleSpeedRange` and both accelerations, by one factor. That is what makes it safe: multiplying a trajectory's velocity and acceleration by the same number leaves its shape untouched and changes only its size, so `.whitewater` still gathers speed as it falls and `.snow` still blows sideways — they just cover more or less ground. Setting `particleSpeed` to the target directly would *not* work: aiming `.whitewater` downward at 30 and then letting its −28 gravity work on it for 2.6s lands it near 100, while `.eyeshine` at 30 with no acceleration stays at 30.

**`ParticleConfig` carries no density, and pace only as a trim.** `speed` defaults to 1.0, the standard itself, and exists for a scene drawn smaller than the screen: the paywall carousel's cells are tanks at a third of the height and take a third of the pace. **Never set it on a journey**; a catalog test fails if one does. An `intensity` trim for per-journey density went with the ramps - its only user was `blackwater-night`'s 0.81, now inside the standard. The non-tank backdrops (Still Water, Open Water, Kelp Garden) used to trim their pace to 0.2 of the ramp so a full tank's pace would not read as restless behind content; with no full tank's pace left they draw at the standard like everything else.

**One layer is off the standard: `river-storm`'s falling band.** `ParticleMotion.fallingBand(travelFraction:)` changes three things at once:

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
| Paywall | `PaywallBackdrop` — the shared `AmbientScene.openWater` palette (pale aqua-blue in Light, deep navy in Dark) with softened bubbles near the edges, no light rays or fish silhouettes; one continuous backdrop behind the first page and the plans |
| Creature carousel (the tour's companion page, the new-tank gate's paywall) | one `TankBackgroundView(palette:…)` per cell, over a journey from that creature's own biome at progress 0.6, with the particle speed trimmed to a third (Features §3.16). A fixed pool of cells recycled as the row moves - five on a phone, six on an iPad - so the page never holds more particle scenes than that |
| Share cards (rendered, not on screen) | **`ShareWaterBackdrop`** — *not* `TankBackgroundView`. A card is rendered by `ImageRenderer`, which cannot capture the Metal particle layer, so the card draws the gradient and rays directly and substitutes a still `StaticParticleField` for the emitters. It follows the app's appearance (injected, since `ImageRenderer` inherits no trait) and adapts its *ink* rather than its water (§3.1.2) |
| Home-screen widget and the watch glance | **`GlanceWaterBackdrop`** - *not* `TankBackgroundView`, for the share cards' reason: WidgetKit renders a still, and the wrist draws the same still from the same snapshot. The same still pieces, but pinned to the journey's dark palette under white type, and Still Water with no tank (§7) |

(The Encyclopedia *species detail* screen keeps a plain background - only the list gets the scene. Settings / the Progress tab / the walk-reminders sheet / Feedback have no water scene.)

**A custom `TimelineSchedule` must skip what is already past.** SwiftUI walks a schedule from the timeline's start up to now, one entry at a time, so a dense schedule costs more on every update the longer its view has been up. The carousel's colour fades redraw 60 times a second (`CreatureCarouselMorphSchedule`), and on 3.3.0 an App Review VM left on the page froze for 22 seconds walking them (Sentry PIXFIN-C, PIXFIN-D). Its entries now replace any redraw before the moment they were asked for with that moment, which is safe because a redraw draws what its date says, never what the redraws before it drew. Any new schedule dense enough to matter takes the same step.

**The active and completed tanks share ONE scene layer, and that is load-bearing.** `TankView.body` mounts the backdrop + creature as a sibling of the phase switch, keyed `.id(tank.id)` - not once inside each phase's content, which is where it used to live. Separate `case` branches of a `switch` carry distinct SwiftUI structural identity, so mounting it per phase meant the active → completed flip destroyed the subtree and **both** `@State` scene objects inside it: the creature scene and the backdrop's own particle field. That teardown lands in the same frame the final step delivery sets the stage transition (the whole progression cascade is one synchronous store turn), so the old scene never got a frame in which to draw the completion bloom, and its replacement - with no record of the stage it was leaving - took the instant sprite swap and parked a fresh node at the scene origin for the rest of the freeze window. The celebration was lost on the *default* completion path. Keying on the tank's id rather than on "is there a tank" is equally deliberate: the scene must reset for a **different** tank, and `currentTank` never goes nil on the way there (a new tank replaces the old one in place), so a plain non-nil check would carry the previous creature's node, swim clock and far-plane phase into it. Re-nesting this into the phase branches reintroduces the lost bloom silently.

**Nothing SpriteKit goes under a `clipShape` whose path moves.** SwiftUI clips what it draws itself by any path, and a `SpriteView` by a still one, but a `SpriteView` under a path that changes every frame keeps a cut of its own that follows nothing: in the commit page's rising water, which it drew through 3.1.3 (Features §3.10), the companion showed its tentacles above the surface and lost its stalk below a line that stayed put until the tank was full, and the tank's particles were sliced the same way. So a moving clip is handed in as a value (`SharedUI.SceneClip`): `TankBackgroundView` clips its SwiftUI layers with it and masks its particle layer's view to it with a Core Animation mask, and `CreatureShowcaseView` masks its scene's view the same way.

**Over-water chrome — the `SharedUI` helpers.** Because chrome now sits *over* the water, `SharedUI/LiquidGlass.swift` carries a family of over-water helpers beyond the base glass ones (Stack §3.0):

- **`glassButtonStyle(tint:)`** - the translucent glass capsule CTA used on onboarding, completion, all four pickers, and the paywall special offer. The main paywall uses `PaywallPrimaryButtonStyle` below. Untinted it is clear glass, which is right for a control that should sit *in* the scene. **Pass a `tint` for one that has to out-compete it** - a colour **wash behind the clear glass**, the same composition the species picker's rows use and at the same strength (`Species.rowTintOpacity`, 0.5): the capsule still passes the water through and still refracts, and it carries the colour. The Reduce-Transparency / snapshot fallback is that wash over the opaque panel, so it approximates the live composite rather than inventing a second, more saturated look. It had an `outline` too, a stroke for a clear capsule on a glass card rather than on water; its one user was the paywall's offer of the monthly plan, which the special offer replaced in 3.0.0 (Features §3.16), so it went with it.

  **The label stays scene-adaptive whether or not the capsule is tinted, and forcing white on the tinted one is the tempting wrong answer.** Measured against the paywall's own backdrop, white text on this wash is **2.51:1** in Light where the adaptive label is **6.79:1** — and the relationship runs the way that implies: white gets *worse* the more transparent the capsule becomes (4.02:1 at full strength, 2.51:1 at 0.5), while the adaptive label gets better. A translucent capsule wants adaptive text, not a stronger tint. Both appearances clear 4.5:1 live (6.79 Light / 7.57 Dark) and in the fallback (8.02 / 8.18). **So do not raise the wash to make a label whiter** — that is the one edit this measurement exists to refuse.

  **The rule is one sentence: every control that moves a screen forward is tinted.** That is the paywall's pinned purchase CTA, the guided flow's Continue button and the special offer's one button, onboarding's Next / Continue / Allow / Done, the completed tank's "Start a new tank", and each of the new-tank flow's four steps. A clear capsule takes its colour from what is behind it, and behind every one of these is the water, so the control a screen exists to collect a tap on ended up with no colour of its own. *(This supersedes an earlier, narrower reading that scoped the tint to the paywall on the grounds that it alone is commercial. The screens differ in what they are for; they do not differ in needing their one forward control to be findable.)*

  **Tint is the only cue a forward control gets**: the attention pulse that made some of them urgent as well as findable is gone (Stack §3.1.1).

  **No control carries a carve-out any more.** The paywall's transaction-abandonment offer took an accent outline and a white wash in place of the accent, because it sat directly above the tinted purchase button and two filled blue capsules one above the other read as a wall of blue; it went in 3.0.0, and the special offer that replaced it is a screen of its own with one button. **Onboarding's "Open Health" was the other carve-out, and is tinted now.** It stayed clear on the argument that it routes *out of the app* to reverse a permission already declined, beside an equally valid "Not now", and that the accent on one of two equal choices is pressure - with tint to earn its way on only on evidence the recovery route was being missed. The evidence came: 22 of the first 60 real users finished the tour without readable steps, and 5 of them ever fixed it. So both Open Health buttons - on the blocked Health page and on the plan page - take the tint, and "Not now" stays beside each as a plain text button (Features §3.10). The reminders page's "Open Settings", offered when notifications were declined before the tour, is tinted the same way, with its own "Not now". None is pulsed. **The walk-reminders card's "Open Settings" is not a carve-out**, though it does the same job: that sheet is not over water, and its button takes `glassProminentButtonStyle()` like the "Allow" it replaces, with no second choice beside it to weigh it against (Features §3.15).

  **Reach for the tint rather than `glassProminentButtonStyle()` over a water scene.** The paywall's purchase CTA was untinted and near-invisible — clear glass takes its colour from what is behind it, and behind that button is the pale turquoise reef, so the one control in the product that has to out-compete everything around it had no figure against its ground. `.glassProminent` was the obvious fix and is the wrong one: it is Apple's **filled** prominent variant and renders as a solid accent capsule with a faint sheen, which stands out by ceasing to be glass. `Glass.tint` was the second attempt and lands close enough to that filled look for the same objection to apply, which is why the tint is a wash behind the glass rather than applied to it. Glass is the thing worth keeping on a screen whose entire surface is a live water scene. `glassProminentButtonStyle()` remains correct on the non-over-water screens (Feedback / Progress / WalkReminders / Watch), where there is no scene to preserve.

  **Where two tinted controls would stack, only the outer one takes the tint** - the rule the retired monthly offer was drawn under, and the one to apply if a screen ever needs a second forward control again.
- **`PaywallPrimaryButtonStyle`** — the main paywall’s Continue buttons on the carousel, walk and plans pages use a deep-blue gradient with a white label, a glass rim and a subtle shadow. The stronger fill keeps the action distinct from Open Water in both appearances; the shared glass helper still handles Reduce Transparency and snapshot fallback. It keeps the existing button padding so the chosen creature and iPad scaling retain their layout. The renewal terms below the purchase button use medium-weight, full-contrast scene text rather than faded secondary text. Terms, Privacy and Restore use the same full-contrast, medium-weight text with underlines; their separators also use full contrast so the footer stays readable over the blue water.
- **`sceneOverlayForegroundStyle(secondary:)`** — text/icon color over the water: white on live glass, **dark** in Light mode when the scene is bright-in-Light, adaptive over the opaque snapshot / Reduce-Transparency fallback.
- **`sceneOverlayNavigationBarStyle()`** — the matching nav-bar title + back-chevron color for the pushed pickers.

  **It applies `toolbarColorScheme` unconditionally, carrying "the system's own chrome" as `nil` rather than as a skipped modifier - and that is a scar, not a style preference.** It shipped as `if live && !(light && bright) { content.toolbarColorScheme(.dark, …) } else { content }`, which is a `_ConditionalContent`: flipping the branch gives **everything the screen root wraps** a new structural identity, so SwiftUI tears the subtree down and rebuilds it. This modifier sits at the root of all four new-tank-flow steps, above a `ScrollView`, over a journey that *changes as the user selects* - and Deep Sea's `deep-sea-descent` is the only one of the five themes' default scenes that is not bright-in-Light. So in Light mode, tapping the **last** card, and only the last card, rebuilt the screen and threw the scrolled-down list back to the top under the user's thumb. The scene step has the same shape (`moonlit-reef`, `firefly-dusk`, `blackwater-night` and `night-lilies` each cross the line inside their own theme). `toolbarColorScheme` takes a `ColorScheme?` precisely so the default is expressible as a value; `SceneOverlay.navigationBarColorScheme(liveGlass:colorScheme:backdropIsBrightInLight:)` owns that decision and `SceneOverlayNavigationBarTests` pins it. **The general rule: a modifier whose "off" state is *not applying it* re-identifies its whole subtree every time it toggles - reach for the API's own optional/`.automatic` value instead.**
- **`sceneOverlayBackdrop(journeyID:)` / `sceneOverlayBackdrop(brightInLightMode:)`** declares the scene's Light-mode brightness so descendants pick the right text color. `SceneOverlay.brightInLightJourneyIDs` contains `freshwater-drift`, `quiet-pond`, `tropical-reef-swim`, `sunset-reef`, Satoyama's `dragon-gate`, `petal-raft`, `maple-fall` and `snow-viewing`, and Amazon's `flooded-forest`, `golden-shallows` and `river-storm`. The `brightInLightMode:` overload handles standalone scenes. The night scenes `firefly-dusk`, `blackwater-night` and `night-lilies` keep white chrome. Their top stops in Light appearance open at V77, V58 and V68 respectively, against V85+ for the bright scenes.

**The "Still Water" scene - the app's "nothing chosen yet" water.** A dedicated, theme-neutral scene over the `Scene.StillWater.Stop1…4` gradient - a **saturated aquarium teal deepening to blue, vivid in both appearances** - painted with `.driftingCreatures`. Every screen that paints it is one where no biome has been picked, so there is no water that would be honest to show and a journey's would be showing a scene the user has not chosen; those screens draw the scene, never a journey. Freshwater's `still-water` journey (Features §3.8.1) wears the same stops and layer as a tank of its own.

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
- **Shipping languages:** English (en-US, the development region), German (de), Spanish (es), French (fr, with Canadian French fr-CA overrides), Italian (it), Portuguese (pt), Japanese (ja), Simplified Chinese (zh-Hans) and Traditional Chinese (zh-Hant). Other locales fall back to English automatically with no rating penalty.
  - **A regional language is a complete copy of its parent, never a partial override, because iOS does not fall back key by key.** Once a bundle has an `en-GB.lproj`, a key missing from that table resolves to the key itself rather than to `en`, so the screen draws `Paywall.Plans.Title`; and a key with a format specifier and no entry is compiled into the table as itself (`Paywall.Plan.PerMonth $9.99`). It was designed as an override layer at first and caught on a simulator in `en-LT`, which resolves to en-GB, then reproduced on its own (2026-10-08). So every catalog that has any of en-GB, en-AU, en-CA, en-NZ or fr-CA carries an entry for **every** key in each of them, the `en` or `fr` value copied wherever the words are the same; a catalog with en-GB carries en-CA too, or a Canadian device can be routed to the British table. **Adding a string means adding its regional copies, and changing an `en` or `fr` string means changing its copies** that don't deliberately differ. A catalog with no regional entry at all has no regional table and falls back to `en` whole, which works. `SharedUITests/RegionalCatalogFallbackTests` fails on a regional table missing a parent key or mapping a key to itself, for the SharedUI catalog.
  - **British English (en-GB)** differs from `en` in spelling (colour, grey, behaviour, metre, catalogue, centre, -ise, -lled, towards, any time, Customise to match iOS's own en-GB, and so on); every other en-GB entry is the `en` text. `en` is American throughout - the colour-morph copy first went in with British spellings and was corrected - and `SharedUITests/EnglishSpellingTests` holds both halves for the SharedUI catalog. en-GB is deliberately not on the snapshot axis (it is the same text, a letter longer at most), and the language-list tests (`ChangelogCatalogTests`, `MorphDisplayNameTests` and the like) leave it out, since none of them is a language of its own.
  - **Canadian English (en-CA)** is built from en-GB's: British -our, -re and -ll (colour, centre, travelled, cancelled, towards) but American -ize and *program*, and *anytime* and *checkmark* as in `en`. A string whose Canadian form matches `en` carries the `en` text. `EnglishSpellingTests` holds it to both rules, and like en-GB it is off the snapshot axis and the language-list tests. Every code is registered in the Xcode project's `knownRegions`; without that the app doesn't advertise the language and the catalogs never surface. Users pick a per-app language through iOS's own Preferred Language picker, reached from Settings → Appearance → Language (Features §3.21).
  - **New Zealand English (en-NZ) is app-only, en-GB's entries copied verbatim**: New Zealand spelling is British throughout, *programme* included, so a new string's en-NZ entry is its en-GB one. **It has no store listing, screenshots or preview, and cannot have**: App Store Connect offers no en-NZ localization, and the New Zealand storefront shows the en-GB listing (Part IV §2), so en-NZ is in neither the Snapfile nor `fastlane/metadata`. `EnglishSpellingTests` holds it to the British spelling, and like en-GB it is off the snapshot axis and the language-list tests.
  - **Australian English (en-AU) is the British one with a single word changed**: Australian spelling is British (colour, centre, -ise, cosy, towards, any time, tick, Customise as iOS's own en-AU has it) except *program*, which Macquarie and the Australian Government Style Manual prefer in every sense. Its entries are en-GB's copied over with that one change, so a new string's en-AU entry is its en-GB one, *program* aside. `EnglishSpellingTests` holds it to both halves, and like en-GB it is off the snapshot axis and the language-list tests.
  - **Canadian French (fr-CA) differs from `fr`** in two kinds. **Typography:** Quebec, and iOS's own fr-CA strings, put no space before ? ! and ;, so every `fr` string that has one carries an fr-CA copy without it; a colon keeps its space, and the guillemets their no-break spaces. **Words:** the iOS system words the Health access guide and the widget how-to draw are taken from the iOS 27 runtime's `fr_CA.lproj` where it differs from `fr` (*Pas* for Steps, *Aucune*, *Accès aux données médicales*, *Mode de concentration*, *Galerie de cadrans*, and the Lock Screen's tap-or-drag line), and one word is Quebec's own: lunch is *dîner* (*pause du dîner*), since *déjeuner* is breakfast there. A string with neither carries the `fr` text. `CanadianFrenchTypographyTests` holds the typography for the SharedUI catalog. fr-CA is off the snapshot axis and the language-list tests.
  - **Spanish, French and Portuguese each cover their whole language on one catalog.** Region sub-tags fall back within a language, so an `es-MX`, `es-419` or `es-AR` device resolves to `es`, `fr-CA` to `fr` (with the fr-CA overrides below on top), and both `pt-BR` and `pt-PT` to `pt` — no per-region work, and none of the script-level split the two Chinese catalogs need (below). Spanish is written in neutral, informal-`tú` register (Apple's own for the locale), avoiding regionalisms so one catalog reads naturally in both Spain and Latin America. Where Apple's own terminology splits across the Atlantic, it follows the `es` reference: Settings is **Ajustes** (not the es-419 *Configuración*), which also matters because it is a tab-bar label with no room to spare.
  - **`pt` is Brazilian Portuguese, and that is the deliberate reading of the bare code.** Apple's own `pt` localization is Brazilian (Portugal is the one that carries the region tag, `pt-PT`), so the unmarked code is not a neutral mid-Atlantic register — it is the Brazilian one, which is also the market that triggered the locale and outweighs Portugal roughly ten to one. So the copy commits: **você** rather than *tu*, **Ajustes** for Settings (matching Apple's pt-BR, not Portugal's *Definições*), *tela de início*, *aplicativo*-side vocabulary. A `pt-PT` device still resolves here rather than falling through to English, which is the point — slightly foreign-reading Portuguese beats no Portuguese. Split out a `pt-PT` catalog only if Portugal ever becomes a market worth its own copy; nothing about this choice blocks that.
  - **Portuguese is the first locale whose possessive is gender-marked, and the tank-completion line is restructured for it.** English "Your %@", Spanish "Tu %@" and French "Votre %@" are all invariant, so every language up to now could put the determiner in the format string and interpolate a species name of any gender. "Seu/sua" cannot — the v1 roster mixes masculine (*polvo*, *peixe-palhaço*) with feminine (*água-viva*, *lula-gigante*, *moreia*), so an invariant "Seu %@" is wrong for a third of it. The fix keeps one format string and moves the determiner onto the noun it agrees with: the `pt` `Tank.Completion.Subtitle` is **"%@ atingiu a maturidade plena."** and each `pt` `Tank.Species.<id>` carries its own article (*"Sua água-viva"*, *"Seu polvo"*). Safe because `Tank.Species.<id>` is read at exactly one call site, feeding exactly that subtitle. **This is a per-language shape, not a schema change** — the five locales with an invariant determiner keep it in the format string, and a locale should only borrow this shape if its possessive is gendered too (German since has, for a sharper reason — below). Watch for the same trap in any *new* string that puts an article or an adjective next to an interpolated species name; the standalone growth-stage names (*Maduro*, *Subadulto*) stay default-masculine, which is the normal Portuguese convention for a label that modifies nothing on screen.
  - **German takes the Portuguese shape further: three genders, not two, and an adjective that declines too.** *Dein/deine* splits across masculine, feminine **and** neuter, and the roster hits all three — masculine for most of it (*Goldfisch*, *Oktopus*, *Riesenkalmar*), feminine for *Ohrenqualle* and *Schneeflocken-Muräne*, neuter for *Seepferdchen*. Masculine and neuter share *dein*, so an invariant "Dein %@" is wrong for exactly the feminine species — a quieter failure than Portuguese's, since it looked correct for twelve of the original fourteen. Same fix: `Tank.Completion.Subtitle` is **"%@ ist jetzt ausgewachsen."** and each `de` `Tank.Species.<id>` carries its own determiner (*"Deine Ohrenqualle"*, *"Dein Seepferdchen"*). Two constraints come with that shape. **The placeholder has to stay sentence-initial**: the determiner is baked into the interpolated value with a capital *D*, so moving `%@` into the middle of the sentence would put a capital "Dein" mid-line in all fourteen species. And **a species name carrying an attributive adjective needs two forms**, because the adjective declines after the determiner and drops to lowercase in a running sentence. The original fourteen dodged this (the blue tang is the compound *Paletten-Doktorfisch*), but **Amazon's red-bellied piranha is the first species that does not**, and it is authored the way the rule requires: the Encyclopedia name is the standalone **"Roter Piranha"** while `Tank.Species.piranha` is the weak-declined **"Dein roter Piranha"**. Do not normalise the two to one string — the capital is correct in exactly one of them.
  - **German is written in informal `du`, and covers its whole language on one catalog.** Apple's own German products moved from *Sie* to *du* in 2021, so informal is the platform register, not a tonal liberty — and it suits a cozy habit app besides. Region sub-tags fall back within the language, so `de-AT` (Austria) and `de-CH` (Switzerland) both resolve to `de`; no per-region work, and no script-level split like the two Chinese catalogs need. Terminology follows Apple's German where it differs from the dictionary answer: Mitteilungen (not *Benachrichtigungen*) for notifications, Einstellungen for Settings, Home-Bildschirm for the Home Screen. Two domain choices worth keeping consistent: a tank is a **Becken** (the actual German aquarium-hobby word, and conveniently invariant in the plural, so `%lld Becken` needs no singular/plural split), and a creature is a **Tier** — *Kreatur* carries a monstrous connotation in German that the warm framing can't afford.
  - **Two German conventions the English source will keep pulling you away from.** **Punctuation:** the Gedankenstrich is the spaced Halbgeviertstrich (– ), *never* the em dash (—), which is an Anglo-American convention; the en dash is also the range dash (*8–10 Jahre*), so a catalog that is correct will contain no `—` at all. Copying an English string's dashes across is the default failure, and it is worth grepping for. **Imperatives:** Apple's German uses the full `-e` form on weak verbs (*Wähle*, *Suche*, *Trinke*, *Versuche*), not the clipped spoken form (*Wähl*, *Such*), while strong verbs keep their short imperative (*Gib*, *Nimm*, *Geh*, *Lass*). Mixing the two inside one app is what reads as unedited — and mixing them inside one *sentence* is what reads as machine-translated.
  - **Italian goes one step past Portuguese and German: the possessive is gendered *and* the predicate agrees.** The determiner splits two ways, *il tuo* / *la tua*, and the roster is eleven masculine against three feminine (*rana pescatrice*, *medusa*, *murena*), so it takes the same shape those two established: each `it` `Tank.Species.<id>` carries its own determiner. What is new is the other half of the sentence. Portuguese could close on a noun phrase and German on a predicative adjective that does not decline, but an Italian predicative adjective agrees with its subject, so *"è cresciuto"* is wrong for a third of the roster and there is no invariant adjective to reach for. The fix is to end on a verb plus a fixed noun phrase instead: `Tank.Completion.Subtitle` is **"%@ ha raggiunto la piena maturità."**, where *piena* agrees with *maturità* and never with the creature. **The same trap sits on two strings that have nothing to do with the species table**, because there the placeholder is the user's own creature *name* and its gender is unknowable: `Share.Caption.Completion` is **"%@ ha finito di crescere"** (the *avere* auxiliary takes no agreement) rather than *"è cresciuto/a"*, and `Share.Portrait.FullyGrown` was the noun phrase **"Piena maturità"** (the portrait card's pill, removed 2026-11-25). The rule to carry forward is simply that no Italian string may close on an adjective that describes the creature. One smaller thing worth not "fixing": Italian needs the article *before* the possessive, so it is *"Il tuo polpo"* and never a bare *"Tuo polpo"*, and because the article agrees with *tuo* / *tua* rather than with the noun, no elision case arises.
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
  - **Over-water chrome text picks dark-vs-white from the *scene's* Light-mode brightness**, not just the system Appearance: `sceneOverlayForegroundStyle` / `sceneOverlayNavigationBarStyle` render **dark** text in Light mode over a bright scene (`SceneOverlay.isBrightInLightMode(journeyID:)` - freshwater-drift / quiet-pond / tropical-reef-swim / sunset-reef / dragon-gate / petal-raft / maple-fall / snow-viewing / flooded-forest / golden-shallows / river-storm, plus the Gallery Open Water scene and the Encyclopedia Kelp Garden scene, which declare `brightInLightMode: true` directly - but **not** Still Water, which was on that list until its palette became saturated in both appearances and its chrome went back to white) and **white** otherwise; every scene is dark enough for white in Dark mode (Stack §3.1.1).
  - `TankScene.didChangeColorScheme(_:)` is invoked from the SwiftUI wrapper via `onChange(of: colorScheme)` to update uniforms without rebuilding the scene tree.
- **Widget timeline** invalidates and rebuilds entries when system appearance changes — `WidgetCenter.shared.reloadAllTimelines()` triggered from `traitCollectionDidChange`.
- **The theme gradient does *not* follow appearance where white chrome sits on it — `SharedUI.ThemeBackdrop` pins the dark stops.** Four surfaces draw the four `Theme.<Biome>.Stop1…4` colors as a full-opacity backdrop with hardcoded white text over them: the Gallery-entry and Creature-detail hero cards, and the two share cards (`CreaturePortraitCard` / `TankProgressCard`) — though the cards reach it only as a **fallback** now, since they draw the tank's own journey water instead (`ShareWaterBackdrop`, §3.1.2). The home-screen widget was a fifth until it moved onto its journey's own water, which it pins to the dark palette for the same reason (§7). The Light halves of those stops are pale by design, so following the appearance meant white-on-pale: measured against white the Light stops run **1.15:1 (Satoyama Stop1) to 4.86:1 (Deep Sea Stop1)**, and **only Deep Sea cleared the 4.5:1 WCAG floor anywhere** — the other four failed even the 3:1 large-text floor at *every* stop. It was worst on the widget, which draws no text shadow: on **Freshwater its whole tile rendered at 1.31:1** against a §3.11 accessibility baseline that promises high contrast. Pinned to the dark stops the same text measures **4.89:1 to 20.93:1**. `ThemeBackdropContrastTests` holds that floor per stop, so a future palette edit that breaks it fails rather than ships.
  - **Why not the other two fixes.** *Darkening the Light stops* would repaint the gallery grid and the completion aura to fix a defect none of them have. *Appearance-adaptive text* (the `sceneOverlayForegroundStyle` move, which is right for the journey scenes) **cannot work here at all**: Amazon's Light gradient spans too wide a luminance range for any single text colour — white bottoms out at 1.55:1 on Stop1 and black at 2.99:1 on Stop4, so neither clears the floor across the four stops.
  - **The precedent is already in the tree:** `CreatureRosterCard` pins `.environment(\.colorScheme, .dark)` for exactly this failure over the Open Water stops, and its light and dark snapshot baselines are byte-identical as a result.
  - **One surface deliberately keeps the ambient appearance**, because it draws no white on the gradient: `GalleryCell` (stops at 0.5 opacity over clear glass so the Gallery water scene reads through, caption *below* the tile). The paywall's theme-band tile was the other, until 3.0.0 retired it.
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
- **Off by default + gated.** A `@Shared(.appStorage("soundEnabled"))` flag (off by default; local appStorage, persists in both configs per §8.1) gates playback alongside scene-visibility + foreground. It gates the soundscape only (loops, rain, thunder); `SoundEffectService`'s creature one-shots (reactions, the bubble stream, stage-up) skip it and keep just the visible + foreground gate. Flipped from the in-scene speaker button and a Settings row (both write the one key). The live service plays at a fixed `ambientVolume` (−6 dB) for a comfortable in-app *absolute* level — separate from the cross-journey loudness match.
- **The weather rain layer is a second player node on the same engine** (`rainNode`, at `rainVolume` 0.22 against the journey loop's 0.5), started and stopped by `setRain(_:sequence:)` with its own sequence count, since it changes independently of the journey loop. The engine runs while either node plays (`stopEngineIfIdle`), so stopping the journey loop no longer stops the engine under a raining sky. Tank holds `rainAudioPlaying` / `rainAudioSequence` and decides `wantsRainAudio` after every action.
- **Thunder is a one-shot, not a layer in the `river-storm` loop** - `thunder-crack` / `thunder-clap` / `thunder-roll`, played through `SoundEffectService` at the exact strike times the lightning is drawn from (§3.1.1 has the scheduling and the gates; `SharedUI.ThunderCue` picks which cue per strike). Three of them because the flash fires on an ~8 s mean interval for as long as the tank is open, and one identical clap every eight seconds would be the least ignorable thing in the app.
- **Those three are mastered to phone-band audibility, NOT to integrated LUFS - and the difference is the whole reason this changed.** The thunder that shipped inside the loop was a pure sub-bass event: **+31 dB in 20–80 Hz and +27 dB in 80–250 Hz over the rain, and exactly 0 dB above it anywhere over 800 Hz.** iPhone speakers roll off steeply below ~500 Hz, so measured through a phone-speaker response against the rain bed it sat **19 dB *below* the rain** - not quiet, absent, on the device most people use. An earlier audition had already boosted it +8 dB, which is why "make it louder" is the wrong lever: boosting inaudible sub-bass only spends headroom. The three cues are instead normalized so their **loudest 400 ms, filtered to 500 Hz–5 kHz, clears the rain bed by +13 / +10 / +8 dB**, subject to the same −1 dBTP ceiling. That leaves their integrated readings at −20.6 / −15.5 / −12.3 LUFS, i.e. the roll looks far hotter than the house ≈−20 LUFS one-shot convention. **It is not - that is K-weighting counting sub-bass the speaker will never reproduce. Do not "correct" these back toward −20 LUFS; that is exactly the edit that made the storm silent.** (`thunder-roll` also carries a static +10 dB bell at 800 Hz for the same reason: it moves energy into the band the phone can play instead of inflating the sub, which keeps it from becoming a boomy blast on headphones.)
- **`river-storm.m4a` is therefore rain only, and the rain got *louder* for free.** Because the loops are normalized on **integrated** loudness, carrying one big low-frequency event forced the bed down 2.91 dB to keep the file at −29.3 LUFS. With the thunder out, the rain-only bed ships at its own −29.3 (measuring −29.4 encoded), 100% dense with a 0.48 dB seam - so it now matches every other journey exactly and is 2.9 dB louder than it was. Its LRA drops from 9.6 LU to 0.9 LU, which is what a steady bed with no events should read. **The generalisable rule: an integrated-loudness target makes every loud event in a loop a tax on that loop's bed, so an event that wants to be loud belongs in a one-shot.**
- **iOS-only surface.** Only the iOS app plays audio (the widget + watch never call the service); `AVAudioSession` config is `#if os(iOS)`-guarded.

### 3.6 App icon (2026-11-26)

`App/Resources/AppIcon.icon`, one Icon Composer file for the iPhone, iPad and watch (`supported-platforms`: shared squares, watchOS circles). **Pixfin's face, nothing else**: its helmet and shoulders in the default yellow suit, cropped close, the cyan eyes and smile and the warm lamps lit, over a vertical pale-water gradient (`#F2FAFD` to `#B9DDEC`, the store deck's blue) in light and a deep-water one (`#163E54` to `#081E2C`) in dark; the tinted appearance is the system's own. It replaced the flat goldfish with footprints (2026-10-26), which read as one more orange-fish icon in search and its footprints as shoes at small sizes.

- **One layer, `pixfin-face.png`** (1024 px, transparent), glass off, a neutral shadow at half strength. It is rendered from the app's own sprites, `diver-body` recoloured through the yellow suit's ramp (`DiverPalette`, `DiverShell.metal`), with the face and lamps drawn over it as `DiverView` draws them in code; redo it from those sources, never redraw Pixfin by hand.
- **No creature in it.** A fish beside the helmet was tried and dropped: it vanished at Settings size and split the icon into two subjects.
- **The face sits inside the watch's circle**: both lamps and the porthole clear the round crop; only the shoulders' outer edges go.

### 3.7 Launch screen (2026-11-26)

Two screens that read as one. **`PixfinLaunchScreen.storyboard`** (the system's, a still) shows Pixfin's helmet and shoulders rising out of pale water in the middle of the screen, the body fading out under the collar so its flat waist never shows, on the named `LaunchBackground` colour (pale water in light, deep water in dark). **`PixfinLaunchView`** (Diver target, shown by `AppFeature` while the first weather load runs) opens on the same picture at the same place and cross-fades into the live `DiverView`, which bobs and blows bubbles and, 0.6 s in (`helloDelay`), raises its right hand (the left one on screen, `DiverPose.greet`) out of the water and waves hello with a cheering face, while bubbles rise through the screen behind it (`LaunchBubbles`: a fixed set of 16 spread across the width, white with a deep-teal rim in light and a white one in dark, `launch-bubble`; they fade in with the cross-fade, since the still has none). The system launch screen cannot animate (iOS shows a snapshot of the storyboard before any code runs, and a GIF shows its first frame), so the shared picture is what joins the two.

- **It never holds the app**: it shows only while the root already waits, so a fast launch sees less of it. Under Reduce Motion the diver is still, its arm fades up and no bubbles rise.
- **One layout, two places**: `LaunchArt` (0.62 of the width, at most 300 pt, centred; cropped at 0.78 of the body, fading from 0.60) and the storyboard's constraints hold the same numbers; `LaunchArtTests` pins them and that the live body lands on the picture. Details: `App/Resources/LaunchArtwork.md`.
- **Replaced** the fish-and-footprints mark on dark teal (`pixfin-launch-mark`, `LaunchMarkTransparent`) with the app icon (§3.6).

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
│   ├── SharedUI/                    // DesignTokens, reusable components, colorsets + String Catalogs - depends on Models. Holds the shared word reveal (`RevealedWords` + `WordRevealRenderer`: a line cut by the system's word boundaries, each word popping in, the accent hero word landing larger, plus its timing and reading time), which the paywall's showcase reel and farewell and the diver's line all draw through
│   ├── AppDependencies/             // HealthKitClient, StoreKitClient, SpeciesRepository, JourneyRepository, etc. — depends on Models
│   ├── AudioServices/               // AmbientAudioService + SoundEffectService + bundled loops — leaf, consumed only by Tank (keeps audio off watch/widget)
│   ├── AppTesting/                  // shared test helpers (Theme, DeviceConfig, Inert*/Unimplemented* stubs, SnapshotAlertOverlay) — only test targets depend on it
│   │
│   ├── Paywall/                     // leaf - depends on Models, SharedUI, AppDependencies, TankBackground (Open Water paywall backdrop), CreatureCarousel (the new-tank gate's carousel), AudioServices and CreatureSimulation (the creatures above the prices), Diver (Pixfin's recap above the prices, 2026-11-24); the showcase's Progression, Onboarding, Widgets, WidgetGuideUI and GlanceShowcase edges went with it (2026-11-20)
│   ├── CreatureCarousel/            // the creature carousel and animated button label; drawn by onboarding and paywall; → Models, SharedUI, AppDependencies, TankBackground, CreatureSimulation
│   ├── Diver/                       // leaf - the diving buddy; drawn by the tank, onboarding and paywall; → Models, SharedUI only. Holds its sprites (`DiverArt`);
│   │                                //   `DiverView`, the whole diver from body + arm (mirrored for the left, behind the body, turned about its plug on its socket),
│   │                                //   its anchors measured from the PNGs as image fractions (`DiverGeometry`, re-measured by `DiverAnchorTests`), poses and
│   │                                //   expressions, code-drawn eyes, lamp glow, idle bob and valve bubbles (off under Reduce Motion and the snapshot switches);
│   │                                //   `DiverShell.metal`, the suit recolouring (`diverShellPaint`: shell brighter than the brightness gap mapped through a
│   │                                //   three-stop ramp per `Models.DiverAppearance` suit, gunmetal untouched, white skips it; paint constants in code, not assets);
│   │                                //   and `DiverLineView` / `DiverWithLine`, its line (`DiverLine`, own String Catalog) through SharedUI's word reveal, beside it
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
│   ├── CreatureDetail/              // → Encyclopedia, Morph, MemoryUI
│   ├── TankMemory/                  // leaf - the tank's camera button and the memory flow (Features §3.15.2)
│   ├── MemoryUI/                    // leaf - the memories' store-less views (cards, Memories section, full-screen viewer), own String Catalog; → Models, SharedUI
│   │
│   ├── Tank/                        // → CreatureSimulation, Progression, CreatureDetail, WalkReminders, ThemePicker
│   ├── Gallery/                     // → Encyclopedia, MemoryUI   (species collection grid and the Memories segment, per-species roster, archived-creature entry)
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
│   │   ├── AppIcon.icon             // the app icon (Icon Composer), shared with the watch: Pixfin's face, below
│   │   └── Assets.xcassets          // launch screen, global tokens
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
- **Leaf features** (Paywall, Encyclopedia, CreatureSimulation, Progression, WalkReminders, HealthSync, Onboarding, Feedback, WhatsNew) depend on `Models`, `SharedUI`, `AppDependencies` - and nothing else feature-shaped. `WhatsNew` is the thinnest of them: `SharedUI` only, and no reducer at all. `Onboarding` is the exception that makes it mid-tier in practice: it links `CreatureSimulation`, whose `CreatureShowcaseView` swims the reader's companion on the meet page and plays its tricks on the commit page, and page one's betta in its drawn tank, on the tank's own motion and reactions, `Widgets`, which is not a feature, for the placement page's real widget tile, `GlanceShowcase` for the watch under it, `Progression`, a leaf, so the meet page's bar and page one's drawn tank count to a first tank's real budget and the plan page projects the reader's week onto the next tank's, through the `StepPace` the paywall's showcase reads too (Features §3.10), and `WalkReminders`, a leaf that presents nothing, so the reminders page queues its reminder through `WalkRemindersFeature.schedule`. Nothing it links depends back on it. `Paywall` takes one of Onboarding's edges. It links `Progression`, a pure rules leaf, so the plan on its showcase promises what the next tank will actually ask for (`ProgressionBudgets.stepsBudget(forTankOrdinal:)`, `WalkPlanProjection`); `Progression` presents nothing and depends on nothing feature-shaped. And from 3.1.1 it links `Onboarding` itself, which makes it mid-tier in practice too: that brings `CreatureDetail` and `Encyclopedia` along, so neither of those two may ever present the paywall again, as the Encyclopedia's locked sections did under freemium, because it would be a cycle. `Onboarding` is linked, for the Tank tab in the showcase (`CompanionTankPhoneScreen`, page one's drawn tank with the reader's companion in it): the tour links nothing that presents the paywall, and nothing it links may ever start to. Nothing the paywall links depends back on it, so it can still be presented from anywhere else. Both also link `CreatureCarousel`, the carousel of every creature lifted out of `Paywall` so the tour's companion page can draw it without linking the paywall, and home to the shared button label that carries the chosen creature: it depends on `Models`, `SharedUI`, `AppDependencies`, `TankBackground` and `CreatureSimulation`, whose `CreatureButtonReactionView` reuses the tank's reaction definitions without copying their animations. It presents nothing.
- **MemoryUI** holds the tank memories' views (`MemoryCardRow`, `MemoriesSection`, `MemoriesEmptyLine`, `MemoryViewerView`, `MemoryViewerPage`), store-less, and depends on `Models` and `SharedUI` only. It is a leaf because the creature detail sheet and the Gallery both draw memories and, being mid-tier, may not depend on each other; it stays out of `SharedUI` so its views and catalog are not copied into the widget and watch products, which never show a memory. It reads no photo: each feature loads thumbnails and photos through `MemoryPhotoRepository` in its own reducer.
- **Diver** holds the diving buddy's art (`DiverArt`: the body and the one arm that plugs into either shoulder) and depends on `Models` and `SharedUI` only. It is a leaf because the tank, the onboarding tour and the paywall all draw the diver and none may link another, and it stays out of `SharedUI` so its sprites are not copied into the widget and watch products, which never show it.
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

**Journeys follow the same by-id rule.** `Tank.journeyID` and `GalleryRecord.journeyID` are string references into the bundled catalog. Once a tank references a journey's id, that journey's catalog entry stays in the bundle forever; to retire one, take it off the picker and keep the data. Unknown ids get the theme-default render fallback.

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

The hero is dramatically simpler than the lifecycle sprites - broad smooth shapes, a very small palette, mostly flat fills, no micro-texture, no fine markings, strong silhouette at thumbnail size. It is drawn to read in a 44 pt circle on the creature detail sheet's colour row and in a 36 pt disc on a roster row, so it is the one asset whose entire job is to be recognised as a colour at very small size.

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

### 5.5 Memory photo files

A tank memory's photo (Features §3.15.2) is two files in the App Group container under `Memories/`, named by `TankMemory.photoID`: `<photoID>.heic`, redrawn at no more than 1500 px on its long side, and `<photoID>-thumb.heic`, at no more than 600 px (sharp on a card, and still a fair picture full screen while the full size is only in iCloud); never scaled up. Both are encoded from the redrawn pixels alone (`CGImageDestination`, HEIC, quality 0.8 and 0.7, no source properties), so no EXIF, GPS, TIFF or device metadata is written, and the camera's orientation is baked into the pixels. Written atomically with `completeUntilFirstUserAuthentication` protection, the full picture first; if the thumbnail then fails the picture is removed and the memory is not filed. All file work is `MemoryPhotoRepository`'s, off the main actor. The slice (`tankMemories`) holds only the id, never pixels, by the gallery's metadata-only rule (§5.3). UI test runs clear the folder with the rest of the persisted state.

**iCloud and the device's space (since 2026-11-25).** The device keeps every thumbnail for good, so the cards draw offline; the full-size picture lives in the user's iCloud, with the device holding it only until it is uploaded and then as a cache iOS may empty. About 600 px thumbnails come to ~40 KB each, ~12 MB per 300 memories, against ~100 MB if every full-size picture stayed.

- **iCloud copy.** One record per photo in the private database, record type `MemoryPhoto` named `memoryPhoto-<photoID>`, with two Asset fields, `photo` and `thumbnail` (`CloudKitMemoryPhotoCloud`). Fetched by name only, so no index; the record type has to be in the container's Production schema before a build ships (DEBUG never touches CloudKit, so it is never created in Development by a save: add it in the CloudKit Console and deploy). It counts against the user's iCloud storage, not the developer's.
- **Upload.** `save` starts the upload once both files are written, without the reader waiting on it. Once iCloud has the files, the full-size one moves to `Library/Caches/Memories/` in the App Group container; the thumbnail stays in `Memories/`. So a full-size file still in `Memories/` is one iCloud has not taken: every launch (`CloudSyncFeature.start`, after the restore and only with an iCloud account) calls `sync(keeping:)` with the photos the device's memories point at, which uploads those still waiting. Without iCloud (signed out, full, DEBUG) nothing moves, and the device keeps both files. A file no memory points at is never uploaded, and a sync never deletes a file: an unreadable slice at a locked launch reads as no memories, and must not cost a photo.
- **Reading.** `loadThumbnail` reads `Memories/`, else downloads the thumbnail alone and keeps it there (a memory restored on a new device or after a reinstall). `loadPhoto` reads `Memories/`, then the cache, else downloads the full-size picture into the cache. A download iCloud has nothing for is `notFound`; one that cannot reach iCloud is `needsConnection`, which the viewer shows as the thumbnail with a line under the date (Features §3.15.2) and asks again the next time the page is shown. The full-size picture is only ever read by the full-screen viewer (`MemoryViewerView`), so only opening a memory touches the network for it.
- **Replacing a memory** removes the old photo (`remove`): its files here and in the cache, and its iCloud record. The id is first written to `Memories/pending-deletes.json`, so a delete iCloud cannot take now is sent at a later launch's sync. A photo replaced while its upload was in flight is deleted again when the upload lands. Files of memories replaced before 2026-11-25 stay on disk unreferenced; nothing sweeps them, for the locked-launch reason above.
- **One sync at a time per photo.** The repository's ledger (`MemoryPhotoSyncLedger`) skips an upload already running, so a save's upload and a launch's never move the same file at once.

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

**Every read counts only samples that began inside its window, and the tank's count is held to what someone could have walked** (2026-11-30, Features §3.3): `HealthKitServiceImpl.samplePredicate` (`.strictStartDate`, ending now) for the cumulative and the per-day reads, and `plausibleSteps` (300 steps a minute since the start) on `cumulativeSteps(since:)`, which the observer, `.refreshSteps` and the access probe all read through.

**Background delivery:** uses `HKObserverQuery` + `enableBackgroundDelivery`. The observer fires an `Effect` that updates the shared step count; `HealthSyncFeature` emits `.delegate(.stepsUpdated)`, which the parent (`AppFeature`) forwards into `TankFeature.progression(.stepsChanged)` — so a step delivery that lands the final bar completes the tank and fans the new state to the widget (via `WatchSyncFeature`, §7). The observer is armed at process launch (Conventions §9), and it calls HealthKit's completion handler *after* the step read, so a background-delivery relaunch of a terminated app has a window to process the delivery before iOS suspends it — best-effort, device-only-testable. **That best-effort window is why the tank-completion push was removed** (Features §3.6): a notification promised on a chain this conditional is one the app cannot keep.

---

## 7. Widget pipeline

The home-screen widget is the **`Widgets` package target** (`TankWidget` + `TankWidgetProvider` + `TankWidgetView`), mounted by the thin `Widget/` Xcode extension's `@main WidgetBundle`. It does **not** run the live SpriteKit scene or the `TankFeature` reducer — it renders a static snapshot, deriving bars / stage / day from `ProgressionBudgets` exactly as the home tab and watch complication do, so the surfaces can't drift.

**Eight families:** system small / medium / large, the **iPad-only extra-large**, **iOS 27's extra-large portrait** on iPhone (declared only on iOS 27, laid out as `large` under the weather sky, Features §3.15.1), plus the three lock-screen accessory families (circular / rectangular / inline), all from one `Widget` switching on `widgetFamily`. The extra-large canvas is roughly 2:1 (752×364 on a 13" iPad) - twice `large`'s width at about its height - so it takes the **medium** family's side-by-side shape at larger type, rather than a stretched `large`.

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
- **The whole-particle field (`VisibleParticleField`) is as busy as the tank, per stretch of open water.** It spends `standardCoverage` of ink counting each mark's opacity, so it is priced at the live field's mean lifetime alpha (`Spec.meanLiveAlpha`: the live count is priced at full opacity and then fades), and over the canvas its exclusions leave open (`Spec.openArea`), not the whole canvas. Priced at full opacity over the whole tile, the extra-large portrait widget (2026-11-22) drew about five baitfish per patch of water for every one in the tank: about three from the opacity, the rest from the sky, words and creature crowding the budget into the water left over.
- **The watch glance draws the same water** (Features §3.4), full-bleed under the time. Its words have no fixed place on seven display sizes, so it measures its rows (an anchor preference) where the widget writes its families' zones out, and the strip the time sits in counts as one. **Every particle is drawn whole**, as on the widget and the share cards (`VisibleParticleField`): none crosses the display's edge or its rounded corners (kept clear as steps under a generous squircle radius), and none sits over or beside the words, the ring or the creature, which reports its art's silhouette (`ImageSilhouette`) so the water between fins stays; whole particles keep 6 pt from the words and the ring and 12 pt from the creature. The backdrop's own field let particles spawn past the edges, which cut a corner snowflake in half on the display. It asks for six lit particles where the tile asks for four, and there is no water while the wrist is lowered. **Its dark palette is in the colour sets**: watchOS has no appearances, so the watch's catalog keeps each stop's Any variant and drops the Dark one, and the first watch build drew the Light stops under white type. Each stop a glance draws carries a `watch` entry with its Dark values, which iOS never compiles; `GlanceWaterBackdropTests` holds the two equal.

**Midnight needs no reload:** each entry is the stored snapshot put through `WatchTankSnapshot.make` again for its own date, so the midnight entry turns the day counter over and starts today's walk from no steps against the last goal read, which is all a widget that cannot read Health knows until the app next writes.

**Reloads are rationed (`WidgetReloadThrottle`, `AppRoot`).** WidgetKit gives the widget a daily reload budget, and every `reloadAllTimelines()` the app sends from the background comes out of it; foreground reloads are free. HealthKit wakes the app with each batch of steps, and each batch used to reload two or three times (one from `HealthSyncFeature` before the snapshot was even written, then one per distribution of the count and of the walk), which spent the budget on step counts and left nothing for the widget's own weather reloads. Now `HealthSyncFeature` sends none, and `distribute` writes the snapshot every time but, in the background (`applicationStateService.isBackground()`), reloads only when the widget would look different beyond its numbers (tank, name, morph, stage, day, the walk's goal met) or the last background reload is 30 minutes old. A skipped reload loses nothing: the next one reads the latest file.

**Weather is the widget's own fetch, saved (`TankWidgetForecast`, `widget-forecast.json`).** The large and extra-large portrait tiles fetch current, hourly and daily weather in the extension and save it to the App Group, since WidgetKit ends the extension between reloads and a reading held in memory was gone by the next one. A reload under an hour after the last fetch draws the saved forecast; an older one fetches, and a failed fetch hands back the saved one. The timeline gets an entry at the top of every hour the forecast covers (up to 12 hours past the fetch, `TankWidgetForecast.horizon`), each drawing that hour's forecast with that day's sunrise and sunset, plus the midnight entry, and asks to be reloaded when the forecast runs out (or at midnight, whichever is first; an hour on when there is no forecast at all). When the reload happens is WidgetKit's call: nothing asks for sooner. Only the widget reads and writes the file, and it holds no location.

**The creature sprite arrives the same way, and for the same reason the watch's does (§2.5): the extension does not link the art catalog.** Xcode copies an SPM resource bundle into every product that links its target, so a widget able to resolve sprites itself would carry a second ~93MB copy of the catalog inside the app. `WatchSyncFeature` writes the current species-and-stage sprite to `CreatureSpriteCache` — the same App Group container the snapshot goes to — downscaled to a 1100px long edge (`CreatureSpriteTransfer.widgetMaxDimension`, larger than the watch's 400px because the binding family is `systemLarge` on the largest **iPhone** — its sprite takes the widget's full width at scale 3, needing ~966px, where the iPad's wider `systemExtraLarge` only needs ~692px at scale 2), and `TankWidgetView` reads it back. **This adds no new failure mode**: a widget that cannot see this write cannot see its snapshot either, and would be rendering stale state regardless. The write is gated on the key actually changing, and only then is a second `reloadAllTimelines()` requested — the numbers change on nearly every distribution while the creature's appearance changes only on a stage advance.

`TankWidgetView.sprite` therefore falls through **cache → catalog → SF Symbol**, exactly like the watch glance. The catalog branch is never taken in the extension and is not dead code: `TankWidgetShowcase` mounts the same view *inside the app*, for onboarding's placement page, the widgets at the top of Settings, the widget how-to's pictures (§3.17) and the App Store deck's 06_Glance, and the app does ship the catalog.

**Tap-through + adoption analytics.** Each family carries a `.widgetURL` (`pixfin://widget?family=…`, built by `WidgetDeepLink`; the `pixfin` scheme is registered in `App/Info.plist`). The app handles the tap via `RootView.onOpenURL` → `RootFeature` → `AppFeature`, which surfaces the Tank tab and records `widget_opened` with the family plus the shared creature context (Stack §11). Separately, `AppFeature` queries `WidgetInfoService` (`WidgetCenter.getCurrentConfigurations`, §2.4) once per process, at the scene's first activation, and records `widget_active { widget_count, widget_families }` when ≥1 widget is placed. **Not at launch, which is where it used to be asked**: the launch cascade also runs for a background relaunch nobody opens, and 238 of a fortnight's 299 `widget_active` came from exactly those launches (§11).

---

## 8. Monetization (subscriptions only)

| | |
|---|---|
| Framework | StoreKit 2 |
| Wrapper | `StoreKitClient` TCA dependency |
| Products | `pixfin.subscription.yearly` (auto-renewing, $44.99), `pixfin.subscription.monthly` (auto-renewing, $9.99), and `pixfin.subscription.yearly.discount` (auto-renewing, $22.99), sold only on the special offer (Features §3.16). `pixfin.lifetime` (non-consumable) is off sale but still restored. *(A fourth, `pixfin.morph`, was the $0.99 colour-morph consumable; retired - see below.)* |
| Free trial | None since 2026-11-24: the first two tanks are free instead (Features §3.16). The yearly plan and the special offer carried a 14-day intro offer until then (7-day until 2026-11-14); the paywall's trial wording went from the code on 2026-12-04 |
| Receipt validation | On-device (StoreKit 2) — no server |
| Purchase presentation | `Product.purchase(confirmIn:)` with the active `UIWindowScene`, never the scene-less `purchase()`. `SubscriptionService` goes through `Product.purchaseConfirmingInActiveScene()`; see *Presenting the payment sheet* below for why. |
| Revenue analytics | `paywall_purchase_succeeded` carries `revenue` + `currency` from `SubscriptionProductInfo`, so ARPU / LTV are analysable in PostHog rather than inferred from plan counts. StoreKit supplies the numeric `price` and ISO `currencyCode` alongside the formatted `displayPrice`; the number is never parsed back out of the formatted string, which would mean undoing a locale-aware format and mis-reading `"34,99 €"`. The pair is **omitted when the price fetch failed** (purchase re-reads the product independently, so it can genuinely succeed without them) — an absent property beats a `0` that would drag every average down. |
| Failure reporting | Restore / purchase failures record `error_code` — a stable, closed set from `SubscriptionError.analyticsCode`, with anything foreign collapsing to `unknown`. A thrown `StoreKitError` or `Product.PurchaseError` (other than `userCancelled`) and an unverified transaction report their own code instead, through `SubscriptionError.storeKitFailed(StoreKitFailure)` (`storekit_network_error`, `storekit_not_available_in_storefront`, `purchase_not_allowed`, `unverified_transaction` and so on, one per case): before that split, two instant yearly-plan failures from Japanese buyers (2026-11-05 and 2026-11-15) could only say `unknown`. **Never `localizedDescription`:** StoreKit and Foundation localize theirs, so a single failure would arrive as one string per shipped language and never aggregate, and the set is unbounded besides. A cancellation is **two** codes rather than one - see *A cancel is two different things* below. |
| Restore purchases | On the paywall; onboarding and Settings carry none (Features §3.17) |
| Offer codes | Redeemed through Apple's sheet from the paywall (Features §3.16), in the App Store, or through a redemption link; recorded as `offer_code_redeemed` by the one transaction listener (below) |

**Two products on sale** (per Features §4): two auto-renewing subscriptions. The non-consumable Lifetime tier ($79.99) is off sale since 3.0.0 but never deleted: it never expires, its buyers' entitlement state is `.lifetime` (no `renewsOn` date), and the products fetch still asks for it, though no page draws it. *(There was a fourth - the $0.99 colour-morph consumable - retired when the morph became free; see below.)*

**Presenting the payment sheet: pass the scene, never let StoreKit guess.** The context-less `Product.purchase()` has to work out a presentation context for itself, and when it cannot it reports `StoreKitError.userCancelled` - which from the app's side is indistinguishable from the buyer tapping Cancel. That is what shipped, and it is what the funnel had been recording: measured on 2026-09-20 over every purchase attempt on record, **19 of the 21 attempts from App Store builds returned "cancelled" 51 to 685 ms after the tap**, less time than the sheet takes to animate in, the fastest being 51 ms; the identical code against sandbox took 3 to 14 s and produced the only completed purchase in the app's history. Second attempts in a session came back faster than first ones (291 -> 51 ms, 559 -> 95 ms, 685 -> 134 ms), which is a cached local refusal rather than a person. Both paywalls are themselves modal sheets, so the sheet StoreKit has to present goes **over one that is already up** - the case a guessed context is least likely to get right. `Product.purchaseConfirmingInActiveScene()` (`AppDependencies`) resolves the scene and is the only purchase entry point; three things about it are load-bearing:

- **`foregroundInactive` counts as presentable, not just `foregroundActive`.** A scene mid-presentation of another modal reads as inactive, which is exactly what a paywall sheet does to it - excluding it would reproduce the bug. Backgrounded scenes are skipped, because they cannot present at all, so the resolver returns nil rather than handing StoreKit a scene guaranteed to fail.
- **The whole purchase is `@MainActor`, rather than a scene accessor the services hold.** `UIWindowScene` is not `Sendable`, so it can never leave the main actor; both `purchase` overloads are main-actor anyway.
- **`#if os(iOS)`, never `#if canImport(UIKit)`.** watchOS imports UIKit and has neither `UIApplication`, `UIWindowScene`, nor this overload - the identical trap §2.4 records for `HealthKitService` and §3.1.1 for `ParticleEmitterFactory`.

What it does **not** rule out is a purchase refused account-side (Screen Time -> Content & Privacy -> In-App Purchases set to Don't Allow refuses instantly too). That would not plausibly account for 100% of attempts including every Apple review pass, but the split below is what will say so either way.

**An empty `currentEntitlements` is not the last word: the group's status is asked as well.** On 2026-11-05, on a device under Xcode's StoreKit testing, `Transaction.currentEntitlements` and `currentEntitlement(for:)` returned nothing for a live subscription, in both the regular and the Home Screen flows, while `Transaction.all` held it and `Product.SubscriptionInfo.status` said "Currently subscribed". The launch reconcile then wrote `notSubscribed` over the saved purchase, so the next launch met the paywall; a regular purchase hid this, because the tank it starts passes the gate. Why those APIs were empty, and whether it happens outside Xcode's store, is not known. So when they come back empty and no purchase in this process vouches, `deriveEntitlement` reads the group's status (`activeStatus(of:now:)`): `.subscribed` inside its period or `.inGracePeriod` counts as premium, and billing retry, a lapse, a revocation or a record that does not verify do not. A status call that fails is no answer. Non-subscribers reach this on every read, so it asks at most once every 5 seconds. **Lifetime is not covered**, since a non-consumable has no subscription status.

**A cancel is two different things, and collapsing them hid the defect above for three weeks.** `SubscriptionError` carries both:

| Case | Source | Means | Reports |
| ------------------- | ----------------------------------- | ---------------------------------------- | ------------------------------------------------------------------- |
| `.cancelled`        | `PurchaseResult.userCancelled`      | the buyer saw a sheet and said no        | `paywall_purchase_cancelled`                                       |
| `.storeKitCancelled`| thrown `StoreKitError.userCancelled`| StoreKit refused the request             | `paywall_purchase_failed`, `error_code: storekit_cancelled`        |

`storeKitCancelled` is deliberately **not** treated as a cancellation anywhere downstream, and the paywall's three existing predicates already give it that for free: it takes the generic failure message rather than *"Purchase canceled"* (which would be a lie - nothing was cancelled), it carries an `error_code`, and it never earns the transaction-abandonment offer, because there is no price the buyer declined (Features §3.16). Before the split it took the cancel branch on all three, which is how a defect affecting every App Store purchase attempt read as ordinary funnel drop-off.

**Restore keeps the single `.cancelled`, and that asymmetry is deliberate.** `AppStore.sync()` has no result type, so a thrown `userCancelled` is the only signal it ever gives for the buyer dismissing the App Store sign-in sheet. There is nothing there to split it against, so splitting it would only lose the meaning. (Its instant `error_code: cancelled` events on review devices may well be the same underlying refusal; the purchase path is where that is now answerable.)

**How to read the result.** The next release settles the root cause without further instrumentation: if `error_code: storekit_cancelled` is what arrives, the sheet is still not opening; if `paywall_purchase_cancelled` returns carrying honest multi-second latencies, the presentation fix worked and those are real buyers declining. **Never read a cancel's count without its latency** - that is the single measurement that separated the two, and it is available on any two adjacent events via `dateDiff('millisecond', ...)`.

**The colour-morph consumable (`pixfin.morph`) is retired, and `MorphPurchaseService` with it.** The morph was $0.99 for a free user and free with a subscription; the hard paywall removed the tier that distinction described, so it is free to anyone who can open the app (Features §4). **No Buy tap was ever recorded in production**, so there are no outstanding transactions in the wild and the removal needed no migration. Four things went: the product and its price fetch, the `PendingMorph` credit that bridged paying at the naming step and the tank being written on confirm, the `Transaction.unfinished` reconcile that honoured an Ask-to-Buy approval or a replay after a reinstall, and `Tank.purchasedMorphs` / `GalleryRecord.purchasedMorphs`, the per-tank record of which varieties had been paid for. `Morph` no longer links `AppDependencies` at all.

**One rule outlives it, and the guard it names is still in the code: a service must not finish transactions it does not own.** `SubscriptionServiceImpl`'s `Transaction.updates` loop used to call `finish()` unconditionally on every verified transaction, which meant a morph consumable arriving there - an Ask-to-Buy approval, or one replayed unfinished from a previous launch - was finished having granted nothing: a paid purchase, silently dropped. It guards on the product being one of its own, stated as ownership rather than as a morph branch, so that file carried no dependency on the morph domain and needed no edit when that domain went. **Keep the guard.** It is what would stop a future non-subscription product being swallowed the same way, and **there is still exactly one `Transaction.updates` iterator in the app** - a second would race it over the same transaction, and whichever won would decide whether the user got what they paid for.

**A cancellation was read from the renewal info, by a second listener, until 2026-11-24.** `SubscriptionServiceImpl` iterated `Product.SubscriptionInfo.Status.updates` and re-read the group's status records at launch, after a purchase or a restore, and on every return to the foreground, publishing `@Shared(.subscriptionEnding)` for the resubscribe banner. The banner went (Features §3.16), and the listener, the slice, `refreshSubscriptionEnding()` and the foreground read went with it. `Transaction.updates` remains the one StoreKit stream the app listens to.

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
- `NotificationsService` schedules the user's own walk reminders (Features §3.6). **Every re-schedule cancels by identifier prefix**: the current `pixfin.walk-reminder.` and the former water reminders' `pixfin.water-reminder.`. Walk reminders are dated one-shots under `pixfin.walk-reminder.<id>.<y-m-d>`, each with its own words and image attachment (Features §3.15). **The trial reminder has a prefix of its own, `pixfin.trial-reminder.`** (one fixed identifier, `pixfin.trial-reminder.yearly`, so a new one replaces the old), never matched by a walk-reminder re-schedule, which runs on every launch and would otherwise take it down days before it was due. Builds up to 3.5.0 queued it, from a purchase that started the yearly plan's free trial, for the day the reader picked on the paywall's reminder page (Features §3.16); launch takes it down only once StoreKit says the trial will not renew (`TrialReminder.withdrawIfObsolete`, `SubscriptionService.freeTrialRenewal()`). It was removed on 2026-10-25, when launch cleared the prefix instead, came back with the reminder page on 2026-11-15, and stopped being queued when that page went on 2026-11-20: only the withdrawal, `hasPendingTrialReminder()` / `cancelTrialReminder()` and the tap's `push_kind` remain, for trials still running (TODO: remove once they are over).
- All notifications user-toggleable per category (`milestones`, `dailyReminders`, `streakAlerts`).
- Reducer schedules → `UNUserNotificationCenter` → fires when triggered.
- **Nothing is scheduled on tank completion.** The completion push is gone (Features §3.6), so the live path and the launch reconcile now archive identically and the payoff is entirely in-scene.
- **Foreground presentation is opt-in — `NotificationPresenter` (`AppDependencies`).** Without a `UNUserNotificationCenterDelegate` iOS silently drops anything that comes due while the app is active, so a reminder due at 14:00 simply never appeared if Pixfin happened to be open. The delegate is installed from `AppLaunch.bootstrap()` and returns `[.banner, .sound, .list]`. It is not `@MainActor` — the delegate's `@objc` requirements are nonisolated, so a main-actor class can't witness them. This doesn't affect the completion push, which is gated at *schedule* time and so is never queued while the app is active.
- **Taps are reported too, through the same delegate - this is what closes the re-engagement loop.** Without a `didReceive` callback iOS tells the app nothing about a tap at all. `NotificationPresenter` implements it and yields a `PushNotificationKind` (`walk_reminder` / `water_reminder` / `trial_reminder` / `other`, classified from the request-identifier prefix its scheduler stamped on it - the `milestone` case went with the completion push, Features §3.6; `water_reminder` is only ever a reminder an older build queued and nothing schedules any more, kept so a tap on one after the update is counted as what it was) into an `AsyncStream`, which `AppFeature` consumes at launch alongside the HealthKit observer; a notification tap surfaces the Home tab and records `push_opened { push_kind }`. **The stream is created and buffered at type-load, not when the consumer attaches** - tapping a notification is frequently what *launches* the app, so iOS delivers the tap during startup, before the feature tree exists to subscribe. A stream built on demand would drop exactly the taps most worth counting.
- **Reminder copy is resolved in-process and re-queued at launch** - iOS's notification daemon resolves deferred keys against the system language and ignores the per-app Preferred Language. Full rationale in Features §3.21. The same goes for the day's goal a walk reminder states: it is formatted into the body when the request is queued, so the tank re-queues the schedule whenever the goal moves (Features §3.15).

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
  - **DEBUG mocks the system-permission services.** `MockHealthKitService` + `MockNotificationsService` (the `liveValue`s of a DEBUG build on the simulator, `#if DEBUG && targetEnvironment(simulator)`, §2.4; a device build uses the real services) return `true` from `requestAuthorization()` with **no OS dialog** - the live dialogs are non-deterministic (their outcome lives in system TCC state), so any test tapping a real permission CTA depends on the mock. The rating dialog is a no-op under `uiTestRun` too (`MockReviewPromptService`, swapped in by `prepareUITestDependencies`): a development build shows Apple's on every request, and it would sit over every tap after it.
- **Target deps + shared helpers.** The target links only **`SharedUI`** (for `AccessibilityID` *and* `UITestLaunchArgument` — the app↔test contract) and **`Models`** (domain enums like `SpeciesTheme`) — nothing else from the app. Selectors are the type-safe constants (`app.buttons[AccessibilityID.Onboarding.conceptNext]`), so a renamed value is a *build error*, not a silent mismatch. Repetitive plumbing lives in a base **`PixfinUITestCase`** (owns the `XCUIApplication`, the deterministic `launch(...)`, `tapButton` that scrolls-into-view) — **not** `AppTesting`, which is in-process `withDependencies` support for unit/snapshot tests that a black-box UI target can't use.
- **Accessibility audit available.** XCUITest can run `try app.performAccessibilityAudit()` per screen (contrast / hit-target / clipping / Dynamic Type) — a check no black-box runner offers. (Currently off on onboarding pending a contrast triage.)
- **VoiceOver is verified manually.** XCUITest reads the accessibility *tree* (confirming labels / identifiers exist and controls are reachable) but runs with VoiceOver **off** — it can't check the VoiceOver *experience* (heading navigation, focus movement on screen change, spoken order). Audit those with the **Accessibility Inspector** (Xcode → Open Developer Tool) and on-device VoiceOver; the authoring conventions are in Conventions §6.9.

---

## 11. Observability

**Weather sky events:** `settings_weather_toggled { enabled }` counts the Settings switch, and `settings_weather_location_resolved { granted }` the location prompt it or the Location row puts up when location was never asked (a grant from either also records `settings_weather_toggled { enabled: true }`, since it turns weather on). `settings_notifications_resolved { granted }` is the same for the Notifications row's prompt. Both also read `false` when the prompt could not be shown. `tank_viewed` includes `has_sky`, read from the same `TankFeature.State.showsSky` that selects the layout at the time of the impression, and `weather_available`, whether that sky draws a forecast (`TankFeature.State.loadedForecast`): `false` with no sky and on the neutral one of a failed fetch, so a failure is `has_sky: true, weather_available: false`. It replaced `weather_unavailable` (2026-12-02), which read `true` only on the failed sky; that property is retired, never to be reused, and rows before the change carry it instead. `tank_weather_retry_tapped { succeeded }` counts a tap on *"Weather unavailable"*, sent once its retry resolves (an abandoned one, by going to the background, sends nothing); it is not background-deliverable. `tank_forecast_opened` counts readout opens and carries the existing creature context only; `settings_location_tapped { granted }` counts the permission recovery route. The prototype's `tank_controls_revealed` id is retired after restoring permanently visible quick pills (Features §3.15), and must never be reused. Authorization and forecast results are untracked. **Never send coordinates, cities, temperatures, conditions or their buckets to analytics.** Location and weather stay on the device apart from the WeatherKit requests needed to obtain the forecast; neither enters a Pixfin persisted or mirrored store.

| | |
|---|---|
| Analytics | PostHog EU Cloud (Frankfurt-hosted, GDPR-friendly, free tier) |
| Crash reporting | Sentry (free tier) |
| Logging | `OSLog` with subsystem `app.rjlabs.pixfin` |
| Performance | Instruments + MetricKit for production telemetry |

**PostHog setup:** the SDK is initialized by the live `AnalyticsService` (in the `Analytics` target) through a `PostHogAnalyticsProvider`, which forwards each `AnalyticsCommand` as a PostHog event (events by id with **typed** properties — numbers stay numeric and aggregate in queries — and screens through PostHog's native `$screen` event rather than a hand-rolled event name). It runs on both the iOS app and the watch app (each builds `Analytics`; the watch fires a `watch` screen view, a `watch_tank_viewed` glance and a `watch_log_delivered` event). The project token is defined once as `POSTHOG_PROJECT_TOKEN_PROD` in `Shared.xcconfig`; each target's `Release.xcconfig` sets `POSTHOG_PROJECT_TOKEN = $(POSTHOG_PROJECT_TOKEN_PROD)`, while `POSTHOG_PROJECT_TOKEN` is empty by default. It's bridged into each target's `Info.plist` as `PostHogProjectToken` and read at runtime. Debug builds register only the `ConsoleAnalyticsProvider` and never start PostHog; Release starts it only when the token is present. `ConsoleAnalyticsProvider` writes each command to the unified log at `.notice` (subsystem `app.rjlabs.pixfin`, category `analytics`, interpolated `.public`), so a Debug run's analytics can be followed without Xcode attached: `xcrun simctl spawn booted log stream --predicate 'subsystem == "app.rjlabs.pixfin" AND category == "analytics"'`. The token is a public client identifier embedded in the binary, not a secret.

**Six ids retired with the hard paywall (Features §3.16), and never to be reused** - older rows keep meaning what they meant: `encyclopedia_locked_section_tapped`, `gallery_cap_banner_tapped`, `gallery_free_cap_overlay_tapped`, `stats_unlock_tapped`, `morph_upsell_tapped`, and `tank_pill_premium_tapped` (which never shipped - the crown deliberately had no tap event of its own). Each named a freemium gate opening the paywall, and there are no freemium gates any more. The `card` parameter went with `stats_unlock_tapped`. The three gate entry points are `onboarding_completed`, `launch_gate` and `new_tank_gate` - the moment the door shut rather than the thing that was behind it. `new_tank_gate` was the "Start a new tank" tap until 2026-11-24 and is the new-tank flow's naming confirm since. Explicit offers add `resubscribe_banner` and `home_screen_gift`, which identify requests for an offer rather than a gate decision. The `paywall_*` funnel's four gate refinements (`theme`, `species_id`, `card`, `variant_id`, `morph_entry_point`) stop appearing with them, leaving `tank_id` / `tank_ordinal` as its only split.

**Two ids and two properties retired with the resubscribe banner (Features §3.16, 2026-11-24), never to be reused:** `tank_resubscribe_banner_viewed`, `tank_resubscribe_banner_tapped`, `is_free_trial` and `days_left`. The paywall's `entry_point: resubscribe_banner` and `presentation: special_offer` values are retired with them.

**Three ids retired with the tank's quick-stat pills (Features §3.15, 2026-11-21), never to be reused:** `tank_pill_reminders_tapped` (the reminders schedule opens from Settings now, `settings_walk_reminders_tapped`, which carries the same `enabled_count`), `tank_sound_toggled` (`settings_sound_toggled` remains) and `tank_progress_share_tapped` (the day-N progress share has no door).

**The morph sheet dropped "offer" from its analytics names on 2026-11-01, properties unchanged**, since nothing on it is sold any more: `morph_offer_opened` is now `morph_opened` (the sheet's impression), `morph_offer_viewed` is now `morph_viewed` (the naming step's row) and the `$screen` `morph_offer` is now `morph`. Rows before the rename carry the old names, so a funnel or screen count spanning the change takes both; the old names are never reused.

**Five more ids and two properties retired with the colour-morph purchase, on the same rule:** `morph_purchase_tapped`, `morph_purchase_succeeded`, `morph_purchase_cancelled`, `morph_purchase_pending` and `morph_purchase_failed`, plus `has_credit` (was an unspent $0.99 credit in hand when the sheet opened?) and `has_bought_morph` (the buyer cohort on the paywall funnel). The morph is free to anyone who can open the app, so none of them describes anything - and **not one of the five ever fired**, since no Buy tap was recorded in the app's history. What is left of that funnel is a chooser's: `morph_viewed` / `morph_opened` as the denominators, `morph_variant_selected` for what anyone looked at, `morph_declined`, and `morph_applied` / `morph_reverted` as the outcomes.

**`morph_button_tapped` retired 2026-11-22**, never to be reused, with the tank's morph button it counted. The creature detail sheet's colour row that replaced it opens the sheet on every tap, so its head is `morph_opened` with `morph_entry_point: creature_detail`; `morph_applied` / `morph_reverted` from that surface carry `tank_id` and `tank_ordinal` as before. The `tank` entry-point value stays reserved for the old rows. **Closing the creature detail sheet re-announces `$screen: tank`, the screen only** (2026-11-22): the sheet reports no screen itself, but the morph sheet nested over it reports `morph`, and without the re-announce every later event read `morph` until the next tab switch or foreground. No `tank_viewed` with it, so the tank's view count stays comparable with earlier builds.

**A seventh id is retired with the empty state, on the same never-reuse rule: `tank_create_first_tapped`.** It was the empty tank's "Create your first tank", one of two doors into the new-tank flow. There is no door on that side any more - a user with no tank opens straight onto the theme step (Features §3.0) - so nothing replaces it: **`theme_picker_viewed` is the top of that funnel now**, and its denominator is the tab being opened rather than a tap. `tank_start_new_tapped`, the completed tank's door, is untouched. Two consequences for reading history across the change. Rows before it hold a tap that no longer exists, so a funnel spanning both sides double-counts the entry unless it is filtered. And **`tank_viewed` stops firing for a tab with no tank entirely** - `TankView` is not built in that state - so the empty-state impressions that used to land there simply end; anything that divided by them (the retired Premium crown's rate, per §3.15) has a denominator that goes to zero rather than one that got smaller.

**Three more ids and a property retired with the last locks inside the app (3.0.0), on the same rule:** `theme_picker_locked`, `theme_picker_journey_locked` and `gallery_locked_biome_tapped` - a tap on a paid theme, scene or Gallery biome that a free user could not open - and `free_cap_applies`, the free gallery cap's flag on `gallery_viewed`. Under the hard paywall those locks drew only before StoreKit answered; every card and cell now opens for anyone who can see it, so those taps report as `theme_picker_selected`, `theme_picker_journey_selected` and `gallery_species_tapped` like any other.

**Seven more ids retired with Settings' subscription block (3.0.0), on the same rule:** `settings_subscription_tapped`, `settings_restore_tapped`, `settings_restore_succeeded`, `settings_restore_empty`, `settings_restore_cancelled`, `settings_restore_failed` and `settings_redeem_code_tapped` (Features §3.17). The first was the app's only cancel-intent signal, a subscriber opening Apple's manage sheet from the card, and nothing replaces it. Restores are reported by `paywall_restore_*`. The first onboarding page no longer offers Restore; `onboarding_restore_tapped`, `onboarding_restore_resolved` and their `restored` property are retired and must not be reused.

**Two ids retired with the offer of the monthly plan (3.0.0), on the same rule:** `paywall_recovery_shown` and `paywall_recovery_accepted`. The special offer replaced it, reported as `paywall_special_offer_shown` and `paywall_special_offer_closed` beside the funnel's own purchase events with `plan: yearly_discount` (Features §3.16).

**One id, a property and two `step` values retired with the old prices page (3.0.0), on the same rule:** `paywall_benefit_viewed` and its `benefit` property, which measured how far down the benefit rows a reader got, and `trial_offer` and `trial_reminder`, the two pages that sat before the prices in the TestFlight builds (Features §3.16). `position` lives on, on `progress_card_viewed` (and on `paywall_creature_chosen` rows until that id was retired with the new-tank gate's carousel on 2026-11-24, never to be reused).

**Retired 2026-11-20 with the showcase, never reused, along with its `scene` and `trigger` properties and the `showcase` value of `step`:** **`paywall_showcase_scene_viewed` was the showcase's drop-off curve (2026-11-14).** One row each time a scene of the guided paywall's showcase starts: `scene` (frozen: `teaser`, the opening on the grown companion, added with the reel's rework later the same day, which moved every other scene one position on; `grows_with_steps`, `daily_goal`, `plan_target`, `sky`, `home_screen`, `wrist`, `reminder`, `outcome`; `grown_up`, the completed-screen scene that came before the plan, is retired with it, later the same day, which moved `outcome` one position back, and is never reused), `position` (1-based in the reader's run, which the weather reader's `sky` lengthens by one), `direction` (`forward` or `back`), `trigger` (`autoplay` or `tap`), and the funnel every paywall step carries. Read the curve from the forward rows, once per reader per scene: a tap back, or a return to the foreground on a scene, reports it again. `outcome` reached is a reader who reached the end, the plan that ends on the free trial's offer; a reader leaving before it shows where. Nothing of what a scene said rides it, since its numbers are HealthKit-derived; not deliverable in the background, as nobody watches a video from there. Two new properties came with it, `scene` and `trigger` (`via`, the obvious name for the second, is retired).

**The `walk` value of `paywall_step_viewed.step` is retired (2026-11-14)**: the walk page was folded into the showcase, which is now the guided flow's first page (its second after the new-tank gate's carousel). Rows before carry `walk` as the first page and `showcase` as the second, so a drop-off curve starts a new series at the change (Features §3.16).

**Three ids arrive with the same change: `theme_picker_continue_blocked`, `theme_picker_journey_continue_blocked` and `theme_picker_species_continue_blocked`.** Continue tapped with nothing chosen, on the three steps that stopped preselecting (Features §3.8). All carry `is_premium`; the scene and creature ones also carry `theme`, and the creature one carries `journey_id` like every other event on its step, because the scene is what the reader is looking at while they choose. They exist to price the change that produced them - dropping a seed makes Continue one tap further away, and this is the only measurement of what that costs. Read each against its step's own `*_viewed`, per tier.

**The naming step's empty field brings one id and one property (3.0.0).** `theme_picker_confirm_blocked` is Start tank refused for a blank name, tapped or reached through the morph sheet's Raise this one, carrying `theme_picker_confirmed`'s payload with no name in it - `variant_id` included when a morph is chosen, which is how a refusal through the sheet shows up; read it against `theme_picker_naming_viewed`. `used_suggestion` rides `theme_picker_confirmed` and `onboarding_companion_named`: whether the name kept is the suggestion the empty field showed, typed out. **`renamed` is retired and never reused**: it said whether the tour's naming page kept a name other than the species' own, which the field opened filled in with (Features §3.12).

**One id and a step name retired with the tour's optional sharing page (2026-11-20), on the same rule:** `onboarding_companion_share_tapped` and the `step` value `companion_share`. The page sat between meet and diver from 3.1.3 through 3.4.1, after an explored growth bar (Features §3.10); rows recorded before keep them.

**One more id retired with the commit page's rating ask (2026-11-21), on the same rule:** `onboarding_review_requested`. The tour asks for no rating now. Rows recorded before keep it.

**`tank_review_prompt_requested` retired 2026-11-23, on the same rule,** with the completed tank's rating ask (a first tank after ≥3 active days). Rows recorded before keep it. Pixfin asks instead, once per install, on its own button (Features §3.7.1 step 6): `diver_review_accepted` (Rate Pixfin, which calls `ReviewPromptService.requestReview()`; requested, never known to be shown), with `moment` `review_offer` (the fourth tap in a row) or `completed` (the first tank's celebration) and the creature context, foreground only.

**One id arrives with today's walk (Features §3.7.3): `tank_daily_walk_met`.** It fires when the tank cheers a met goal - at most once a day, and only when the loop plays in front of somebody, so it is never a background event and stays off the background allowlist. It carries the connect prompt's shape (`tank_id`, `tank_ordinal`, `day_number`) and **nothing about the walk itself**: today's steps and the goal are HealthKit-derived measurements, and a goal met at 3,000 and one met at 12,000 must look identical here. Read it against the days that had a `tank_viewed`.

**The diving buddy's visits bring eleven ids and a property (Features §3.7.4): `diver_visit_shown` and `diver_line_tapped`, each with `moment`** (`hello`, `goal_met`, `stage_up`, `completed`, `widget_suggestion`, `tapped` for a tap on the diver resting between visits, and `revealed` for the line said when the tank comes back into view with the app open, both since 2026-11-21, `sound_offer` for the tour's sound question and `creature_tap_demo` for its acted-out tap on the creature, both since 2026-11-22, and `weather_offer` (the weather question, `weather_tip` while it was a tip without buttons) and `reminders_tip` for the two after the tour, since 2026-11-22, and `review_offer` for the rating request on the fourth tap in a row, since 2026-11-23) and the tank's creature context, **the widget offer's two answers, `diver_widget_guide_opened` (Show me how) and `diver_widget_guide_declined` (Not now), the sound offer's two, `diver_sound_turned_on` (Turn on sound) and `diver_sound_declined` (Not now), the weather offer's two, `diver_weather_turned_on` (Turn on weather, whether or not location was then allowed, which is never sent) and `diver_weather_declined` (Not now), and a second tank's share offer's two (moment `completed`, 2026-11-23), `diver_share_tapped` (Share, which also reports `tank_completion_share_tapped`, or `tank_completion_share_picker_opened` when the tank kept memories) and `diver_share_declined` (Not now), and the rating request's one (2026-11-23), `diver_review_accepted` (Rate Pixfin; `diver_review_declined`, its Not now, is retired with that button 2026-11-25, never reused)**, with the same properties. `diver_visit_shown` fires as a visit begins, and again when the buddy already on screen takes on a new moment (a hello turning into a met goal's high five, any visit into the completed tank's). A visit begins only on a tank in front of somebody, so none of the eleven is a background event. **None carries the line, its key, the companion's name or a number from the line** - a goal line can state today's steps, a completion line the days the tank took.

**The Progress tab brings four ids and a screen, and retires the Stats sheet's (3.0.0).** `progress_viewed`, `progress_share_tapped` (retired 2026-11-25 with the tab's Share button, never reused), `progress_connect_health_viewed` and `progress_connect_health_tapped`, each with `is_premium`, and `$screen: progress`; `stats_viewed`, `stats_share_tapped`, `stats_connect_health_viewed`, `stats_connect_health_tapped`, `tank_pill_days_tapped` (the Stats pill) and `$screen: stats` are retired and never reused. Replaced rather than renamed, because a tab is visited far more often than the sheet behind an unlabelled pill was opened, so the two histories are not one series. The tab's reach is the share of people with a `tank_viewed` who also have a `progress_viewed`, against the pill's 24 of 79 in the 60 days before it. `progress_steps_week_changed { weeks_ago }` counts moves of Your steps' week menu, carrying the week it lands on (0 this week, up to 3) and nothing of that week's steps; a choice of the week already on show reports nothing. `progress_activity_level_info_opened` counts opens of Activity level's info sheet, with no properties: the reader's band is a measurement of them. `progress_card_viewed { progress_card, position, is_premium }` is how far down the tab a visit reads: a card reports the first time in a visit it is half on screen, and a return reports the cards already on screen at once, so a card's reports over `progress_viewed` is the share of visits that reached it. Read it by `progress_card`, never by raw `position` across releases, since three cards are drawn only sometimes. The property is not `card`, which named the Stats cards on the retired `stats_unlock_tapped`: a property name is global, and one reused for another vocabulary mixes the two in one breakdown.

**The walk-reminders sheet's ids say walk since 2026-11-01**: all thirteen, from `walk_reminders_viewed` to `walk_reminders_dismissed`, the four auth events and the open-settings pair included, and the `walk_reminders` screen. They kept their water names through 3.0.0, so **rows before the rename carry `water_reminders_*` and the `water_reminders` screen**, and a funnel spanning it takes both; the old names are never reused. Rows before 3.0.0 are water reminders and rows from it walk reminders, which the app version on each row tells apart. `push_opened`'s `push_kind` gained `walk_reminder` for the new requests and keeps `water_reminder` for a tap on one an older build queued (Stack §9); a funnel over reminder opens has to take both.

**Retired 2026-11-20 with the reminder page, never reused, along with `days_before`, `authorized` and the `reminder` value of `step`:** **The paywall's reminder page brought six ids and one property (2026-11-15), and `step: reminder`** (Features §3.16). `paywall_reminder_day_chosen { days_before }` per pick, changes of mind included; `paywall_reminder_continue_tapped { days_before }` (2, preselected, unless the reader changed it); `paywall_notifications_auth_resolved { granted }`, the system prompt's answer; `paywall_notifications_off_shown` and `paywall_notifications_open_settings_tapped` for a reader who declined notifications before; and `trial_reminder_queued { authorized, days_before }` when a purchase that starts the yearly plan's free trial queues the reminder. All carry the paywall funnel; none is deliverable in the background. `days_before` is 2 or 3, never the date, which with the walk time would say when the reader walks. **`trial_reminder_scheduled` stays retired** and is not reused: it counted the fixed reminder of the free week, two days before its end, up to 2026-10-25. `authorized` is back with the same meaning it had there, and `push_kind: trial_reminder` too, a tap on the reminder, as it was. The `trial_reminder` value of `step` stays retired: the new page is `reminder`.

**Creature context is one payload, defined once and shared.** Four events answer "what was on screen": `tank_viewed`, `widget_opened`, `push_opened` and the wrist's `watch_tank_viewed` (`tank_progress_share_tapped` was a fifth until it was retired with the tank's pills, 2026-11-21). They all carry the same five properties - `tank_id` · `species_id` · `journey_id` · `creature_stage` · `creature_stage_index` - because their whole value is being readable against each other: a widget tap and a tank view describing the same creature differently cannot be joined. The phone's four build it from `TankFeature.State.creatureContext`, which is why `AppRoot` can report a growth stage without linking `Progression`; the watch derives the same shape from its synced snapshot, and adds `day_number`, the day its glance draws on the wrist's own clock, because the wrist has it to hand while the phone would have to reach for a clock to say it. `tank_viewed` adds `sound_enabled` for the reason in Features §3.8.2 - it is the only event that can report the standing state of an opt-in preference rather than a flip of it - and carries that one even with no tank, since unlike the creature properties a preference always has a value. It also adds **`steps_segment`**, how many of the bar's growth segments are lit, present only while a tank is *active*. Nothing else reports the bar's position - `tank_archived_to_gallery` fires only on completion - so without it a tank whose owner is not walking emitted nothing at all. It is carried beside `creature_stage_index` rather than read off it because it names a different bar: the creature's ladder has one segment per stage transition while the journey paces its scenery on its own resolution, so a `steps_segment` equal to the stage is the correct reading and one equal to the journey's segment would mean the event had read the wrong bar. **The two used to part company on value as well** - the stage was floored by `Tank.highestStageIndexReached` and so could sit ahead of the bar - and since that floor was dropped they report the same number (Features §3.7.1). Rows recorded before then can legitimately show the stage ahead of the segment; later rows cannot, and one that does is a bug. Two things `steps_segment` is deliberately not. **Never a delta or a fraction:** a count of the user's steps is HealthKit-derived data that must not reach a third party, where which of five segments the bar draws is a fact about the screen. And **never a steps-access flag:** that answer arrives from an async HealthKit probe which resolves *after* this event fires - measured in production, every session, by 4ms to 706ms - so the property could only ever report the optimistic pre-probe default. `health_sync_authorization_changed`'s `granted` is where access is answered. **It is not the connect prompt's denominator, though an earlier version of this paragraph said so**: it fires once per process whether or not a tank exists, and the prompt needs an active one, so a session that onboards, declines Health and then starts a tank recorded its one `granted: false` on the empty state - under the onboarding paywall - and nothing when the prompt went up. The prompt now reports itself as **`tank_connect_health_viewed`**, on the appearances `tank_viewed` counts: beside that event whenever a report of the tank finds the prompt drawn, and from the access answer's own arrival when that answer is what puts the prompt on a tank screen someone is already looking at (`TankFeature.State.reduce(canReadSteps:)` returns it). It carries `tank_id`, `tank_ordinal` and `day_number`, and so does `tank_connect_health_tapped`, so the tap rate splits by how long a tank had sat stuck - without step access nothing on the tank moves at all. (It carried `water_segment` in that slot while water still grew the creature.) **Read it per distinct `tank_id` rather than as a raw ratio**: every sheet closing over the tank is an appearance, so one tank in a few minutes of ordinary use recorded seven impressions on a device log, and a raw rate mostly measures how often somebody opens sheets over it. The Progress tab draws the same prompt, as `progress_connect_health_viewed` and `progress_connect_health_tapped` (Features §3.19), but counts its impression once per visit rather than per appearance, since it has no tank to key on; its visit count is `progress_viewed`. **From builds through 2.1.2 `health_sync_authorization_changed` carries locked-device false negatives**: a probe that could not open Health's store reported `granted: false` - 48 of 421 background probes over 30 days, on 12 devices that all read `true` at other times - so before reading `false` as a denial rate, drop the `false` events recorded out of the foreground (classified the way the `tank_viewed` note below describes). Nothing real is lost that way, since a device that is genuinely denied also reads `false` on the launches its owner opens. Later builds report only a real answer (Features §3.3). **`tank_viewed` additionally carries `is_premium`, the standing tier of whoever is looking.** That is the one reading the property has everywhere it rides - the new-tank pickers, the Gallery, Settings, the Progress tab, the Encyclopedia and the morph funnel carry it too, `morph_applied` and `morph_reverted` among them as the tier of whoever made the change - and no purchase event carries it at all. (An earlier version of this paragraph called `tank_viewed` the only event carrying it, which was never true.) It rode `paywall_purchase_succeeded` too until that was read off a device log: there it was taken from the entitlement the success had just produced, so on every real purchase it was `true`, and a property constant in practice segments nothing. Worse than inert, it made one global property name mean two things - the viewer's standing tier here, "did this purchase grant" there - which is how a breakdown gets read wrong. Reading it off pre-base `state.entitlement` instead is the same tautology inverted, since every paywall entry point is gated on *not* being premium; the one non-constant case is a success whose derived entitlement is not premium, and the honest signal for that is the `delegate(.subscribed)` the reducer already refuses to send, not a flag on the event that fired anyway. **What it answers has changed with the hard paywall.** It was the Premium crown pill's denominator - the pill is gone, and with it every standing upsell inside the app. What it reports now is the **cohort**: a `tank_viewed` with `is_premium: false` is somebody inside their grace, seeing out the tank they were already running, since nobody else reaches this screen without paying (Features §3.16). That makes it the only measurement of how big the grandfathered population is and how fast it drains - and the rows before the change are not comparable with the rows after, because the same `false` used to mean a free user with a free tier. It is only ever recorded from an app somebody opened, since a tab that loads during a background relaunch reports nothing until the first activation (below). Carried on every tank view rather than only the active ones - like `sound_enabled` and unlike the bar segment, because an entitlement always has a value - which also splits every other tank-tab number by tier, something person profiles being off would otherwise make impossible. The one stale-read window is a fresh install whose CloudKit restore has not landed: the slice is persisted, so a normal launch reads last-known-good before the StoreKit reconcile confirms it, and `morph_applied`'s copy of this property carries the same caveat. Two rules travel with it. **The stage is always both the id and the index**, matching `progression_creature_advanced` so the stage columns join - ladders run 3-7 stages, so `adult` is index 2 for an octopus and index 4 for a goldfish, and neither half reads alone. And **an absent tank means absent properties, never blank ones**: a `""` species would show up as its own species in a breakdown, and a zero index would read as a tank full of hatchlings.

**Archived creatures report journey and days-to-complete instead of a stage**, since a gallery record is terminal by definition - `tank_completion_share_tapped`, `gallery_entry_viewed`, `gallery_share_tapped` and `gallery_record_tapped` all carry `journey_id`, which on a species roster is the *only* axis that separates two raisings of one creature. **`tank_completion_share_tapped` counts portraits handed to the share sheet** (2026-11-25): a completed tank that kept memories opens a picker instead (Features §3.7.1), reported as `tank_completion_share_picker_opened` with the same payload (`AnalyticsEvent.tankCompletionShare`) plus `memory_count`, and the portrait picked there reports `tank_completion_share_tapped` as the circle does without memories, a memory `memory_share_tapped` with `source` `completed_tank`. Not deliverable in the background. The new-tank flow carries it too, from the journey step onward (`theme_picker_species_*`, `theme_picker_naming_viewed`, `theme_picker_confirmed`): no tank exists yet whose id could join those events to the `tank_created` that reports the journey, so dropping it there is what would make per-journey funnel drop-off unanswerable. **`is_premium` rides every step of that flow, from the button that opens it (`tank_start_new_tapped`) through `tank_created`**, where it used to stop after the journey step: the flow is a funnel read per tier (does a free user who meets four locked biomes still start a tank?), a step without the tier leaves that funnel with a split denominator and a merged numerator, and `theme` cannot stand in for it, since Freshwater is picked from both tiers. The button was among the last to get it, and its case is the same one a step further out: its denominator is `tank_viewed`, which already split by tier, and the flow's own first event cannot stand in for it, since the tab's root mount leads there as well. (`tank_create_first_tapped` was the other button and is retired - see above.) **The `paywall_*` funnel carries a third variant of this shape and is deliberately none of the above.** Its `theme`, `species_id`, `card`, `variant_id` and `morph_entry_point` describe **what gated the user** rather than what they are raising, so the tank rides every step as `tank_id` · `tank_ordinal` alone and its species, journey and theme are a join away on `tank_created`. `presentation` rides every step beside them and is neither gate nor tank: it is the shape the sheet took, which is why it is merged in next to the gate rather than folded into it. `acquisition_source` rides every step too, whichever gate opened the sheet, as it rides `onboarding_completed`: where the reader told the onboarding tour they heard about Pixfin, read from the tour's answers and absent where it never asked, the one channel split the funnel has without person profiles. No stage either, because the gate only goes up over no tank or a finished one, so the stage would be absent or the last one every time; Features §3.16 has the full reasoning. Don't normalise the three into one payload: they carry different things because they are answering different questions from targets with different reach - and on this one, reusing a name for the tank is what would make the event self-contradictory.

**A pushed screen's `*_viewed` event has to count what its `$screen` counts, and a pop is where the two come apart.** PostHog derives `$screen_name` from the most recent `$screen` and stamps it onto everything after, so a pushed destination announces one - and the hosting navigation stack is the only thing that can see which destination a pop *revealed*, while the payload belongs to the destination. The stack therefore announces the screen and tells the revealed destination to re-report itself (`screenReappeared`). **Every destination needs that, and the set grows silently**: the reveal switch is exhaustive, so a *new* destination cannot be forgotten, but an existing one gaining a route that reveals it compiles perfectly well. Both defects this has produced were exactly that shape - browsing the encyclopedia recorded four `screen: encyclopedia` against one `encyclopedia_catalog_viewed`, and the later colour-morph entry, pushed from the Varieties list that the species entry and the archived-creature entry both draw, broke both of them at once (nine `screen: species_detail` against five `species_detail_viewed`). When adding a screen, check what it is pushed *from*, not just where it sits.

**"Nothing can be pushed above it" is not a reason to skip the re-report, and that carve-out cost a third defect.** The morph entry sat in the no-report bucket on exactly that reasoning, which is true about *pops* and false about reveals: a **tab return** announces the stack's `currentScreen`, and that walks to the deepest destination - so parking on a morph entry and coming back to the tab announced the screen with no impression behind it (two `screen: morph_detail` against one `morph_detail_viewed` on a device log). It read the browse-to-wear rate high, since `morph_detail_viewed` is the denominator for `encyclopedia_wear_morph_tapped`. **A reveal is any way a destination comes back**, and the Gallery stack has three: a pop, a sheet dismissal, and a tab return. Every destination on it now re-reports, with no exceptions left to reason about.

**A pop is not the only reveal.** A **paywall or sheet dismissal** reveals whatever it was opened over, and a **tab switch** reveals whatever that tab was showing when it was left - the pushed screen whenever the user was mid-flow. Every one of those owes a `$screen`, and `AppFeature` hands the tab-switch case to the stack rather than deciding it, since only the stack can see whether the root or a pushed destination came back.

**A re-tap of the tab already selected is not a reveal, and reports nothing of its own.** SwiftUI writes that same tab back through the `TabView` selection binding - measured on the iOS 26.5 and 27.0 simulators - and TCA sends every binding write, so a re-tap announced the tab again: a second `screen: settings` and `settings_viewed` with nothing changed on screen. `AppFeature` now sends `tabAppeared` only when the selection changed (`onChange` on its `BindingReducer`). What a re-tap does change reports itself. Over a pushed screen it pops the stack to its root, writing the path or the `navigationDestination` binding a few milliseconds *after* the selection, so the stack's own pop reveal reports the root exactly as tapping back does - where before it, the re-tap announced the screen being popped, and on the Gallery re-reported it too. At a root it scrolls to the top, which is neither a new screen nor a new Progress visit. **Rows from 2.1.2 through 2.3.0 carry those re-taps.** Each shows up as a `$screen` repeating the one immediately before it, and from 2.2.0 a re-tap at a root also re-fired the tab's view event.

**The converse holds too: a screen that arrives covered reports nothing until it is revealed.** Finishing onboarding seats the guided paywall on the tank before the tab mounts, so the tab's own load happens under the sheet. It reported `$screen: tank` and `tank_viewed` regardless, and the stack's reveal reported both again when the sheet closed - so a fresh install counted its empty state twice, and put a `tank` screen on record for a view nobody could see while the paywall was up. `TankFeature` now reports nothing from a load or a restore re-report while a paywall is seated, and the reveal carries the tab's whole report. A reinstall is where the restore half matters: onboarding runs again, and the CloudKit restore races its paywall, so the reveal reads the restored tank as it is by then and reports it once. **A paywall presented after the load is untouched** - a completion detected at launch still reports the tank it found, which really was on screen before its paywall slid over it - provided the load happened in the foreground: one that waited for the first activation (next paragraph) finds the sheet already up by then and leaves the report to the reveal.


**Nor does a screen nobody opened, and a background relaunch is that case.** A HealthKit step delivery (Features §3.3) or a message from the watch relaunches a terminated app with nobody looking, and the scene connects and builds the tank tab anyway, so its load reported `$screen: tank` and `tank_viewed` on launches no user opened. PostHog on 2026-09-13 put **423 of the previous fortnight's 622 `tank_viewed`**, and 423 of 773 `$screen: tank`, in sessions that never reached the foreground. The same launches inflated active days and retention - one read counted 130 active days across 40 real users where only 95 held any interaction - and each would have been a Premium crown impression nobody saw. `TankFeature` now reports its load only while the scene is active, read off `isForeground`, which `AppFeature` forwards from the app screen's `onChange(of: scenePhase, initial: true)` (`foregroundChanged`) before the tab's `.task`-backed `.onLoad` runs. The tank does not watch `scenePhase` itself: with two views sending on the same change, SwiftUI delivered the tank's while the root store was still processing the other, a re-entrant send TCA warns about (2026-11-25). A load out of sight **owes** the report to the first activation (`launchReportOwed`), so a relaunch the user later opens is counted once, on that open, and one nobody opens is not counted at all. The owed report reads the tank as it is at that moment, steps a background delivery added included, so a CloudKit restore that lands before it adds no correction of its own; and a paywall seated in between - a completion reconciled at launch, or a background step delivery finishing the tank - leaves the report to the reveal, on the covered-screen rule above. An ordinary launch can take the owed path too, when the tab loads a moment before the scene finishes activating (in production the report and PostHog's `Application Opened` land within a few milliseconds of each other), and apart from the reconciled completion just described, the only thing that changes is that sliver of timing. **`tank_viewed` and `$screen: tank` from builds through 2.1.2 still carry those launches**, so filter them before comparing them with anything later: keep a report only when the device's latest lifecycle event before it is `Application Opened` rather than `Application Backgrounded`, or when an `Application Opened` follows it within two seconds, since a cold launch reports the tab a few milliseconds before PostHog records the open. **`widget_active` is gated too, by a different mechanism**: `AppFeature` asks for widget adoption at the scene's first activation instead of from the launch cascade the app delegate runs for every launch, so a launch nobody opens records nothing and one opened later records once (§7). **From builds through 2.1.2 it still includes background launches** - 238 of a fortnight's 299 events came from launches nobody opened - so filter it the same way before dividing it by `tank_viewed`. The What's New auto-present waits on the same activation (Features §3.22), and `whats_new_auto_presented` never shipped without it.

**Subscription diagnostics separate policy from presentation.** `subscription_check_started` records the launch reconcile starting; `subscription_check_resolved` records its return after the entitlement and resolution flag have been published; `subscription_check_delivered` records the completion action reaching the root. The latter two carry monotonic `elapsed_ms`, and all three carry `is_premium` and `entitlement_resolved`. The renewal-status/product read runs as a separate effect: its completion is not required to settle a held gate. `RootFeatureTests.stalledSubscriptionEndingDoesNotHoldTheGate` holds that secondary request open while the entitlement answer reaches the app and seats its paywall.

`paywall_gate_decision` records changes to the last policy evaluation, with `gate_decision` (`waiting`, `allowed`, `paywall_requested`), `entry_point`, `is_premium`, `entitlement_resolved`, `tank_status` (`none`, `running`, `completed`) and the `selected_tab` before the gate brings Tank forward. Re-evaluating an unchanged decision records nothing. This is a diagnostic, not a new funnel impression: `paywall_viewed` remains the view-load signal. A requested decision with no subsequent view event identifies a gap between policy and presentation.

`paywall_prices_loaded` records a usable product response with `product_count`. The existing `paywall_prices_load_failed` now distinguishes `failure_reason: no_products`, `missing_required_products` (an incomplete special-offer response), and `request_failed`. Returned-but-unusable responses include `product_count`; request errors include `error_code`, `error_domain` and `error_number`, never localized error text. Both outcomes keep the paywall's existing funnel attribution. An empty result alone does not establish which App Store region or configuration caused it.

**That per-surface gating is now a backstop rather than the rule: the delivery layer itself is default-deny in the background.** Every surface above was gated one at a time, and the list only ever grew - the two `health_sync_*` events were still reaching PostHog from launches nobody opened as late as 2026-09-16, one device emitting the pair at 02:37 and again at 05:11 with no `Application Opened` between them and its last `Application Backgrounded` at 01:39. `AnalyticsServiceImpl.flush()` now reads the live application state once per batch and drops every command whose event is not `AnalyticsEventId.isDeliverableInBackground`. It is the complete choke point by construction: nothing in the app calls `track` / `screen` / `send` directly, so `enqueue` + `flush` is the only route a command takes to a provider - **keep it that way, because a caller that bypasses the flush bypasses the gate.** `.screen` is dropped outright, since a screen view is a claim that somebody is looking at it.

**It is an allowlist rather than a blanket drop, because two things genuinely happen while the app is backgrounded**: a creature growing, or a tank completing, off a HealthKit step delivery (the whole cascade - `progression_creature_advanced`, `progression_tank_completed` and the canonical `tank_archived_to_gallery`, which nothing can report afterwards; steps are the only thing that grows a creature and they arrive in the background as often as not). *(A third used to be the completion-push events, background-only by construction; they went with the push - Features §3.6.)* The second is **`offer_code_redeemed`** for a code redeemed while the app was closed: the transaction listener meets it at the next launch, that launch can be a background relaunch, and the listener finishes the transaction there, so it is never delivered again (§8).

Of these four, only `paywall_gate_decision` with `gate_decision: paywall_requested` survives background delivery (`AnalyticsEvent.isDeliverableInBackground`): a paywall asked for out of sight is the case the diagnostics exist to explain. The three `subscription_check_*` events and the `waiting` / `allowed` decisions are gated like any other event. They were allowlisted at first, and since the reconcile starts on every launch, every HealthKit or watch relaunch sent all four, burying the dashboard in launches nobody opened; rows before the change carry them. `paywall_viewed` and product-load outcomes keep their existing foreground-only delivery policy.

**`default` is `false`, so a new event is gated until somebody decides otherwise**, which is the safe direction - a new event wrongly gated is missing data in one place, where a new event wrongly sent is the noise this removes - but it does mean the membership is a decision rather than something derivable, and `AnalyticsBackgroundDeliveryTests` pins the exact set so widening it shows up in a diff. **The per-surface gates stay, and are not redundant**: the delivery gate *drops*, while `TankFeature`'s owed report *defers* to the first activation, so a relaunch the user later opens is still counted once. Removing the owed report in favour of the delivery gate would turn those into no report at all. **The gate is Release-only**, and that is a deliberate asymmetry rather than an oversight: DEBUG's provider list is the console, so nothing leaves the device to gate, and wiring it there would put `UIApplication.shared` on a path any test can reach - the DEBUG `liveValue` is what a suite gets whenever it does not override `analyticsService`, and a `.xctest` bundle is not an app. The behaviour is covered by unit tests against a stub instead, which is better evidence than watching a console go quiet.

**Whether the revealed destination also re-reports its VIEW event is a per-stack answer, and the two stacks answer differently.** The Gallery's pushed destinations are **browse surfaces** - a roster appearing again really is a roster appearing again - so they re-report, and `gallery_viewed` and its siblings mean the same thing however the screen came back. The new-tank flow's four pickers are **the steps of a linear funnel**, so re-reporting a step the user is retreating through, or never left, would count it as another entry and inflate every conversion rate measured against it; that stack announces the screen and stops. The consequence is deliberate and worth knowing when reading the data: **`screen: theme_picker` legitimately out-counts `theme_picker_viewed`**, and the same for its three siblings. Revisit only alongside a decision about what those four steps should count.

**The morph sheet was the one closure that announced nothing at all - not even a screen.** Every other reveal in the app announces one; this sheet is seated on Tank but opened from two places, so `TankFeature` could not own the case (closing it reveals the tank from a variety's encyclopedia entry, the morph button until 2026-11-22, and the pushed naming step from the creature-naming row) and the navigation stack had never been given it. `$screen_name` therefore kept reading `morph_offer` (now `morph`) - or `paywall`, where the user had followed the premium line - for everything after: a device log recorded eight events that way in one session. The sheet also owes its OWN screen back when the paywall it opened over itself closes, which only it can see. **That one re-announces the screen and deliberately not `morph_opened`**, which is the purchase funnel's impression: counting one open as two, for exactly the people who stopped to look at the paywall, would bias the measured conversion rate in step with the outcome.

**The ingestion region is EU, and deliberately not configurable.** `PostHogAnalyticsProvider.euHost` hardcodes `https://eu.i.posthog.com` (Frankfurt) instead of bridging it from a build setting, so no config edit can move user data to the US region. Pair the token with a project created in PostHog's EU region.

**Every default capture switch is turned off but one** in `PostHogAnalyticsProvider.configure(_:)`, because the SDK ships with most of them on and Pixfin's explicit event registry is the whole contract:

- `personProfiles = .never` — every event is anonymous and no person profile is ever built. `.identify` commands are dropped; nothing in the app sends one, since Pixfin has no accounts. **Consequence worth stating: with no person properties, anything you want to segment an event by has to ride on the event itself** — `is_premium` is carried explicitly wherever that split matters, rather than being available globally.

  **`has_bought_morph` was the sharpest case of that rule, and it retired with the purchase it measured.** The $0.99 morph existed to create payers rather than revenue (Features §4), so the only question worth asking was whether buyers subscribed *more* than matched non-buyers - a cohort comparison, which is exactly what no person property is available to express, so the flag rode on `paywall_viewed` and `paywall_purchase_succeeded`. It was derived rather than counted into a new slice, from `Tank.everPurchasedMorph` / `GalleryRecord.everPurchasedMorph`, which read the per-tank purchase map rather than the applied id so that a buyer who reverted stayed a buyer. All of it is gone with the price, and **the flag never once carried `true`**, because no morph was ever bought. The rule it illustrated stands: a split you want has to ride on the event.

  **`morph_entry_point` is the second one, and it exists for the same reason.** The morph sheet opens from three surfaces - the naming step, the creature detail sheet's colour row (`creature_detail`, Features §3.7.1; the tank's morph button, `tank`, until 2026-11-22) and a variety's encyclopedia entry (Features §3.14) - and the tank button was built on the guess that a screen reachable any day converts better than one that opens once per fifteen-day tank. Every event in the funnel carries it, `morph_applied` included, so the three are comparable rather than summed - which is also why that event now reads the entry point off the sheet rather than hardcoding `tank`, as it did while the tank button was the only mid-tank surface. It used to ride the `paywall_*` funnel too, when a sheet's upsell line opened the paywall; that line went with every other in-app paywall route, so the value appears only on morph events. It is **its own property rather than folded into `source`**, which already means "which of three water-logging surfaces" - property names are global, and reusing one would mix two vocabularies in a single breakdown.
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

- **Keychain** for any sensitive data (none expected in v1; placeholder for future auth). It also holds two non-sensitive flags that have to outlive deleting the app, whether a first and a second tank were ever started (`firstTankStarted`, `secondTankStarted`, §2.3).
- **App Transport Security**: enforced default (HTTPS only).
- **Third-party SDKs are minimized:** PostHog (anonymous analytics, EU-hosted, every autocapture disabled) and Sentry (crash reporting). No advertising SDKs, no social SDKs, no Firebase, no third-party authentication.
- **No advertising, no tracking, no IDFA access.** Pixfin is permanently ad-free (per Features §4). No AdMob, no UMP, no ATT prompt. App Store Privacy Nutrition Label declares "Data Not Used to Track You."
- **No remote configuration.** All app behavior is hardcoded in the binary. No remote feature flags, no remote A/B tests, no remote kill switches. Eliminates network-dependent config-failure modes, reduces attack surface, and keeps the app fully functional offline. Behavior changes ship via App Store updates only.
- **HealthKit data is never sent to analytics, crash reporting, or any other third party.** Stays on-device or in the user's own iCloud (CloudKit private database).
- **IAP receipts**: validated on-device via StoreKit 2 — no receipt-validation server.

---

## 15. Open questions / decisions to revisit

- [x] **In-app review prompt timing** (RESOLVED: Pixfin asks). The onboarding tour's commit page asked a second after its hold until 2026-11-21 (Features §3.10), and the first tank's completion (≥3 active days) asked after the gallery save animation until 2026-11-23. Since then Pixfin asks once per install on its own button - the fourth tap in a row on a first tank past 15,000 steps, else that tank's celebration - and `AppStore.requestReview(in:)` is called only on its Rate Pixfin (Features §3.7.1 step 6). Settings' Write a Review stays the other door to a rating.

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


