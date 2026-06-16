# Pixfin — Technical Stack

> Architecture: **The Composable Architecture (TCA)** by Point-Free.
> All feature decisions in `FEATURES.md` are implemented through this stack.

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
- **Shared state** — `@Shared` property wrapper makes user data (tank state, hydration log, settings) trivially synchronized between the iOS app and its widget (a shared App Group container on the same device). The **watch is a separate device** — App Group containers don't reach it — so it syncs over `WatchConnectivity` instead (§2.5).

### 2.2 Feature tree (planned)

```
AppFeature (root)
├── TankFeature                  // main aquarium scene
│   ├── CreatureSimulationFeature  // SpriteKit bridge state for the central creature (fish, octopus, jellyfish, seahorse, etc.)
│   ├── ProgressionFeature         // metric → growth rules (v1.0: steps + water; v1.1: + sleep; v1.2: + mindful)
│   └── CreatureDetailFeature      // tap-the-creature sheet: name, species, "did you know?"
├── WaterLogFeature              // manual water entry + reminders
├── HealthSyncFeature            // HealthKit read/write coordinator
├── GalleryFeature               // creature-roster collection (one matured creature — fish or non-fish — per archived tank)
├── ThemePickerFeature           // tank theme picker (subscriber-gated for premium themes); also `SpeciesPickerFeature` + `CreatureNamingFeature` for the new-tank flow's later steps
├── EncyclopediaFeature          // browsable species reference (educational layer)
├── StatsFeature                 // v1 weekly stats screen — rolling 7-day step bar chart (PixelPot-style); pushed from Tank's days pill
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
| `hydrationLog` | `[HydrationEntry]` | `.fileStorage` (App Group) |
| `userSettings` | `UserSettings` | `.appStorage` |
| `iapEntitlements` | `Entitlement` | `.fileStorage` (App Group) — `Entitlement` is a Codable struct, so appStorage doesn't fit. Written **only** by `SubscriptionService` implementations (purchase / restore / launch reconcile / `Transaction.updates`); every premium-gating feature reads this one slice. |

App Group identifier: `group.app.rjlabs.pixfin` — shared by the iOS app and its widget. **The watch cannot read this container** (App Groups don't cross the phone⇄watch boundary); it gets its data via `WatchConnectivity` (§2.5). The watch app and *its own* complication share a separate App Group on the watch.

**Per-build-config strategy.** The table shows the *conceptual* persistence; the concrete `SharedKey` differs by build configuration (CONVENTIONS.md §8.1). DEBUG persists locally (App Group `.dev` container; `galleryRecords` is in-memory + launch-seeded), RELEASE adds a CloudKit mirror to the irreplaceable slices (§5.2). Key ids and data shapes are identical across configs, so call sites are agnostic.

### 2.4 Dependencies (`@DependencyClient`)

Every side effect is a `@DependencyClient` so it can be swapped in tests.

```
HealthKitClient        // v1.0: reads steps; writes water. v1.1: + reads sleep. v1.2: + reads mindful minutes.
NotificationsClient    // schedules milestone alerts
StoreKitClient         // subscription transactions, entitlement checks
CloudSyncService        // CloudKit sync coordinator
HapticsClient          // milestone celebrations
AmbientAudioService    // per-journey ambient soundscape (AVAudioEngine, gapless loop)
AnalyticsClient        // privacy-respecting events
WidgetInfoService      // reads WidgetCenter.getCurrentConfigurations for widget-adoption analytics (§7)
MailComposeService     // wraps MFMailComposeViewController for in-app feedback (FEATURES.md §3.20); falls back to a mailto: link
```

`WatchSyncService` (§2.5) and the by-id snapshot stores `WatchSnapshotStore` / `WidgetSnapshotStore` (§7) round out the App-Group/WCSession surface; the latter two are plain static stores, not `@Dependency` clients. Not every `@Dependency` is a side-effect client: `AppInfo` is a pure value provider — app version + OS + a friendly-mapped device model + locale — feeding the in-app feedback diagnostics footer (FEATURES.md §3.20).

The `HealthKitClient` protocol surface stays stable across the phasing — v1.0 ships it with `requestAuthorization(for: [Steps, WaterIntake])`, and v1.1 / v1.2 extend the requested types in-place. Sleep + mindful permission requests fire from `HealthSyncFeature` on first launch after the relevant update lands, not from onboarding (which stays at the v1.0 two-permission shape per FEATURES.md §3.10).

All live under `AppDependencies/` with `Live`, `Preview`, and `Test` implementations colocated per file.

### 2.5 Watch ↔ phone connectivity (`WatchConnectivity`)

App Group containers do **not** cross the phone⇄watch device boundary, so the watch can't read the `@Shared` slices above — it mirrors them over a live link. The watch is therefore a **remote control + glance**, and the **phone is the source of truth**.

- **`WatchSyncService`** (`AppDependencies`, both devices) wraps `WCSession`. Phone→watch is `updateApplicationContext` (latest-wins, battery-friendly, survives backgrounding). Watch→phone is `sendMessage` when reachable, falling back to `transferUserInfo` (a queued, guaranteed-delivery transfer) when not. It exposes an `events()` `AsyncStream` and is `#if canImport(WatchConnectivity)`-guarded so non-watch builds still compile.
- **`WatchTankSnapshot`** (`Models`) is the phone→watch contract — and the iOS widget's view-model too (§7). It **embeds the `Tank`**, so both surfaces derive water/steps bars, growth stage, and mood through the same pure `ProgressionBudgets` rules the phone uses — no duplicated progression logic — plus phone-computed fields (`todayWaterCount`, `dayNumber`, `currentLifetimeSteps`, gallery/days counts). Built once via the shared `WatchTankSnapshot.make` factory.
- **`WatchSyncFeature`** (`AppRoot`, phone-only, no UI — mounted by `AppFeature` like `HealthSyncFeature`) observes every synced `@Shared` slice and, on any change, **fans a fresh snapshot to both glance surfaces** from one place (`distribute`): the watch (over `WCSession`) and the iOS home-screen widget (cache to the App Group file `WidgetSnapshotStore`, then `WidgetCenter.reloadAllTimelines()`, §7). It **re-pushes on `reachabilityChanged`** (which fires when the session activates): the launch push can otherwise race `WCSession` activation and be dropped, and that re-push is what lets a relaunched phone resync the wrist instead of stranding it on a stale tank. Inbound "log water" requests are routed to Tank's canonical `quickAddWaterTapped` (tagged `.watch` for analytics attribution), so a watch log behaves exactly like a phone log (persist → progression → stage/completion → HealthKit mirror → analytics).
- **`WatchAppFeature`** (`WatchUI`) drives the watch app: optimistic logging (a tap bumps a local `pendingLogs`, reconciled to 0 when a fresher snapshot lands), milestone haptics derived from snapshot stage/completion transitions, and a `canLogWater` gate mirroring the phone's quick-add guard (no tankless no-op logs).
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
- **No design system reinvention.** SwiftUI's built-in `Material`, `Shape`, type ramp, color tokens, and animation curves. Pixfin's identity lives inside the SpriteKit aquarium scene; everything around it is stock iOS that users immediately recognize.
- **HIG over personal taste.** When a design choice conflicts with the HIG, the HIG wins. Enforced in code review (even solo) and on TestFlight via the "does this look like a stock Apple app with a custom scene?" smoke test.
- **No competing visual languages.** The aquarium scene uses 2D cartoon art (Flash-cartoon aesthetic — bold outlines, smooth shading, flat-shaded color; naturally-proportioned marine creatures with realistic anatomy, not anthropomorphic mascots); the chrome uses Liquid Glass. They coexist by living in clearly separate visual zones — cartoon art never bleeds into navigation, glass never bleeds into the tank.

### 3.1 Tank rendering pipeline

```
TankFeature.State
    ↓ (TCA observation via @ObservableState)
TankSceneView (SwiftUI wrapper)
    ↓ (SKScene update at 60fps tick)
TankScene (SpriteKit)
    ↓ (renders the central creature node, water shader)
GPU
```

The SKScene reads the latest TCA state via a `WeakStoreReference` and updates node positions/animations on each `update(_:)` tick. State changes flow one-way: TCA → SpriteKit. Touch events flow up: SpriteKit → store action.

### 3.2 Animation discipline
- Marine creatures: sine-wave body curvature for fish; tentacle-undulation for octopus/squid; bell-pulse for jellyfish; upright drift with dorsal-fin flutter for seahorse. ~10-12fps simulation tick (lower than render rate, smoother visually)
- Plants/coral: keyframe stages with interpolated transitions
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
- **Default + only language at launch:** English (en-US). Other languages fall back automatically with no rating penalty (per FEATURES.md §7).
- **Future locale additions** (Spanish / Portuguese / Japanese — triggers in FEATURES.md §7) ship via standard Xcode `.xliff` export → human translator → `.xliff` import. No third-party translation SDK in v1.
- **Strict rule (enforced from day one):** zero hardcoded user-facing strings in code. Every string runs through the catalog even while only English is supported. SwiftLint custom rule flags any literal `String` passed to `Text(_:)`, `Label(_:)`, alert titles, etc. that's not a `LocalizedStringKey`. Prevents painful retrofitting when locales are added.

### 3.4 Light + dark mode

- Pixfin follows the user's **system Appearance** — no in-app override toggle in v1. Per FEATURES.md §3.18.
- **Color sourcing rules (enforced in code review):**
  - SwiftUI semantic colors only: `.primary`, `.secondary`, `.tertiary`, `.accentColor`, `.background`, `Color(.systemBackground)`, etc.
  - Custom colors live as named entries in `Assets.xcassets/*.colorset` with both *Any Appearance* and *Dark* variants set
  - **No hex literals in Swift code.** SwiftLint custom rule flags `Color(red:green:blue:)`, `UIColor(red:...)`, and any `init(hex:)` extension call outside the asset-catalog wrapper layer.
- **Liquid Glass material** adapts automatically — no per-mode tuning needed for the chrome.
- **SpriteKit tank scene:**
  - Sprite atlases (creatures) are shared across modes — line art and base shading are mode-invariant.
  - The scene's **tonal / lighting layer** swaps based on `traitCollection.userInterfaceStyle`: water gradient, light-caustic shader uniforms, and ambient overlay color shift between Light and Dark.
  - `TankScene.didChangeColorScheme(_:)` is invoked from the SwiftUI wrapper via `onChange(of: colorScheme)` to update uniforms without rebuilding the scene tree.
- **Widget timeline** invalidates and rebuilds entries when system appearance changes — `WidgetCenter.shared.reloadAllTimelines()` triggered from `traitCollectionDidChange`.
- **Testing:** `swift-snapshot-testing` captures every reducer's view in both `.light` and `.dark` color schemes. Snapshot diff failures block merge.
- **Pre-launch asset audit:** every `*.colorset` and `*.imageset` in `Assets.xcassets` validated to have both Light and Dark appearance variants. CI script greps for missing entries. **Exception:** creature growth-stage sprites in `SharedUI/Resources/Assets.xcassets` are mode-invariant by design (line-art + base shading don't change between Light/Dark — see §3.4 sprite bullet); they ship a single *universal* image and are excluded from the Light/Dark requirement. The audit script must skip the per-species sprite folders.

### 3.5 Audio (ambient soundscapes)

Each journey plays a quiet, looping **ambient soundscape** on the Home tank scene (per FEATURES.md §3.8.2). One merged loop per journey; the app never mixes layers at runtime.

- **`AmbientAudioService`** — a `@Dependency`-registered `actor` in `AppDependencies` wrapping `AVAudioEngine`. `play(journeyID:)` / `stop()` are its whole surface; the Tank reducer drives them through effects (never inline), and tests swap in `Inert` / `Unimplemented` / `Recording` stubs.
- **Gapless looping.** An `AVAudioPlayerNode` schedules a pre-decoded `AVAudioPCMBuffer` with `.loops` — sample-accurate, so the authored crossfade seam survives. (`AVAudioPlayer.numberOfLoops` can drop a frame at the wrap; the async `scheduleBuffer(...)` overload must be avoided — it suspends until the buffer finishes, which for a loop is never.)
- **Session.** `.ambient` + `.mixWithOthers` — obeys the hardware ring/silent switch and layers over other apps' audio without interrupting it.
- **Assets — by id, in the bundle.** One `<journeyID>.m4a` per journey under `Sources/AppDependencies/Resources/Audio/`, resolved by id (`Bundle.module.url(forResource: journeyID, …)`) just like the sprite convention (§5.3.1). A journey with no file resolves to silence (no crash). Loops are AAC 256k, ~0.9 MB each; the shipped asset is the **merged** loop (raw layer files / WAV masters are working files, never bundled).
- **Loudness standard.** Every loop is normalized to **≈−29 LUFS** (K-weighted, ITU-R BS.1770) with a **−1 dBFS true-peak ceiling** — *not* peak-normalized — so journeys match *perceived* loudness, not just peak. `freshwater-drift` is the reference level.
- **Off by default + gated.** A `@Shared(.appStorage("soundEnabled"))` flag (off by default; local appStorage, persists in both configs per §8.1) gates playback alongside scene-visibility + foreground. Flipped from the in-scene speaker button and a Settings row (both write the one key). The live service plays at a fixed `ambientVolume` (−6 dB) for a comfortable in-app *absolute* level — separate from the cross-journey loudness match.
- **iOS-only surface.** Only the iOS app plays audio (the widget + watch never call the service); `AVAudioSession` config is `#if os(iOS)`-guarded.

---

## 4. Module structure

**Per-feature SPM targets, one `Package.swift` at repo root.** The Pixfin codebase is a single Swift package with many internal targets — one per feature, plus shared `Models`, `SharedUI`, and `AppDependencies` targets. The iOS app, widget extension, and watch app are thin Xcode targets that depend on the package products they actually need.

This shape is chosen specifically because Pixfin ships **three Apple targets in v1** (iOS app, Widget, Watch — per FEATURES.md §3.1, §3.4). With three targets, the per-file Target Membership matrix becomes a maintenance burden almost immediately. SPM products replace that matrix with a declared dependency graph the compiler enforces.

### 4.1 Repository layout

```
Pixfin/
├── Package.swift                    // single package, ~15 internal targets
├── Sources/
│   ├── Models/                      // Tank, Companion (marine creature), Journey + Keyframe + ParticleConfig, Entitlements, @Shared keys — zero internal deps
│   ├── SharedUI/                    // DesignTokens, reusable components — depends on Models
│   ├── AppDependencies/             // HealthKitClient, StoreKitClient, SpeciesRepository, JourneyRepository, etc. — depends on Models
│   ├── AppTesting/                  // shared test helpers (Theme, DeviceConfig, Inert*/Unimplemented* stubs, SnapshotAlertOverlay) — only test targets depend on it
│   │
│   ├── Paywall/                     // leaf — depends on Models, SharedUI, AppDependencies
│   ├── Encyclopedia/                // leaf
│   ├── CreatureSimulation/          // leaf (SpriteKit bridge state)
│   ├── Progression/                 // leaf (metric → growth rules)
│   ├── WaterLog/                    // leaf
│   ├── HealthSync/                  // leaf (background coordinator, no UI surface)
│   ├── Stats/                       // leaf — weekly stats screen, reads HealthKit via AppDependencies (uses SwiftUI Charts for the bar chart)
│   ├── Onboarding/                  // leaf — built
│   ├── Feedback/                    // leaf — bug/idea form → support email via MailComposeService (FEATURES.md §3.20)
│   │
│   ├── ThemePicker/                 // → Paywall   (also hosts `SpeciesPickerFeature` + `CreatureNamingFeature` for the new-tank flow's later steps)
│   ├── CreatureDetail/              // → Encyclopedia
│   │
│   ├── Tank/                        // → CreatureSimulation, Progression, CreatureDetail, WaterLog, ThemePicker, Stats
│   ├── Gallery/                     // → Encyclopedia
│   ├── Settings/                    // → Paywall, ThemePicker, Feedback
│   │
│   ├── AppRoot/                     // → Tank, Gallery, Settings, HealthSync   (planned name; avoids clash with the App/ Xcode target folder)
│   ├── Root/                        // → AppRoot, Onboarding
│   ├── Widgets/                     // iOS home-screen widget (TankWidget + provider + views) — mounted by Widget/; → Models, SharedUI, AppDependencies, Progression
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

**`EntryPoint.swift` is the only file in each Apple-target folder that owns the `@main` attribute.** It is intentionally thin: declare the SwiftUI `App` (or `WidgetBundle`), wire any `UIApplicationDelegateAdaptor` (e.g., Sentry / TelemetryDeck init), and instantiate the root store from the package. All app logic lives behind that boundary in package targets — the `Root` package product for the iOS app, `Widgets` for the widget, etc. (Reducer types inside those packages keep the `*Feature` suffix — `RootFeature`, `TankFeature` — but the package targets / folders that contain them drop the suffix.) This matches the PhotoCRM pattern: `EntryPoint.swift` holds the `@main`, `RootFeature.swift` (inside the `Root` package target) holds the actual reducer + view.

**Per-feature String Catalogs** live next to their feature target as `Sources/<Feature>/Resources/Localizable.xcstrings` (e.g. `Sources/Encyclopedia/Resources/Localizable.xcstrings`, `Sources/Settings/Resources/Localizable.xcstrings` — per §3.3). Each feature's catalog is namespaced by its target's `Bundle.module` so the identical filename across targets does not collide. Global strings (chrome, nav, errors) stay in `App/Localization/Localizable.xcstrings` under the iOS Xcode target folder (not the `App` package target).

### 4.2 Xcode target → package product wiring

Each Apple-required target depends only on the package products it actually uses:

| Target | Package products it depends on |
|---|---|
| iOS app (`App/`) | `Root` (transitively pulls everything) |
| Widget extension (`Widget/`) | `Widgets` (→ `Models`, `SharedUI`, `AppDependencies`, `Progression`) — renders a cached `WatchTankSnapshot` from the App Group (§7), not the live SpriteKit scene |
| Watch app (`Watch/`) | `WatchUI` (→ `Models`, `SharedUI`, `AppDependencies`, `Analytics`, `WaterLog`, `HealthSync`, `Progression`) |
| Watch complication (`WatchWidget/`) | `WatchComplications` (→ `Models`, `AppDependencies`, `Progression`) |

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
- **SharedUI** and **AppDependencies** depend only on `Models`.
- **Leaf features** (Paywall, Encyclopedia, CreatureSimulation, Progression, WaterLog, HealthSync, Onboarding, Feedback) depend on `Models`, `SharedUI`, `AppDependencies` — and nothing else feature-shaped.
- **Mid-tier features** (ThemePicker, CreatureDetail, Gallery, Settings) may depend on leaf features they present. They never depend on each other.
- **Tank** is the thick aggregator — depends on every sub-feature it composes (CreatureSimulation, Progression, CreatureDetail, WaterLog, ThemePicker).
- **AppRoot** depends on the three tab features + HealthSync.
- **Root** depends on `AppRoot` + `Onboarding`.

(Bare names above refer to package targets / folders; the reducer types inside them keep the `*Feature` suffix per §12.1 — e.g. `Sources/Tank/` contains `TankFeature.swift`.)

Convention layered on top of the compiler:

- **Children expose `delegate` actions only; parents react.** The leaf rule `Paywall` → presentable from any feature only works because `Paywall` imports zero feature targets. Same for `Encyclopedia`.
- **Entry-point context flows down via `State.init(entryPoint:)`; results flow up via `delegate(...)`.** The paywall doesn't need to know who triggered it — just that an enum case identifies the trigger for analytics and post-purchase routing the parent owns.
- **`AppDependencies/` clients never import a feature.** Stateless leaves.

If a planned dependency would create a cycle, lift the shared concern into `Models/` (via `@Shared` state) or into a new leaf feature. This rule is what prevents the navigation graph from collapsing back into a tangle.

---

## 5. Persistence

All persistent state goes through Point-Free's [`swift-sharing`](https://github.com/pointfreeco/swift-sharing) library — the same `@Shared` system used for cross-target state in §2.3. **No SwiftData. No Core Data. No separate ORM.** The persistence strategy is whatever swift-sharing exposes.

| Data | Strategy |
|---|---|
| User settings, IAP entitlements | `@Shared(.appStorage(...))` — UserDefaults (App Group suite) |
| Tank state, hydration log, gallery | `@Shared(.fileStorage(...))` — file-based in App Group container |
| Cached HealthKit aggregates | `@Shared(.inMemory(...))` for live values, `.fileStorage` for last-known-good snapshot |

### 5.1 Why swift-sharing instead of SwiftData / Core Data
- **TCA-native** — no two-source-of-truth problem between a database and reducer state
- **App Group sharing is trivial** — the same `@Shared` key works across the iOS app and its widget (same-device App Group). The watch is a separate device and syncs over `WatchConnectivity` instead (§2.5), not by reading these keys.
- **Testable** — strategies are swappable via `withDependencies` in `TestStore` tests
- **No schema migration ceremony** for simple model changes — `Codable` round-trips handle it
- **Lighter** — no `ModelContainer` lifecycle, no SQLite layer for the data volumes Pixfin needs

### 5.2 Sync strategy — IMPLEMENTED (RELEASE only)

CloudKit sync is built and verified on device. The hard requirement it meets: a user who deletes the app and reinstalls on the same Apple ID recovers their tank state, hydration history, gallery roster, days-active set, and difficulty-ramp ordinal. It runs in **RELEASE only** — DEBUG persists the same slices locally (App Group `.dev` container) and never touches the network (CONVENTIONS.md §8.1). The `MirroredValue` schema is deployed to Production. Still open: continuous account-state observation (§5.2.4) and a sync-status UI surface — both optional polish; the sync itself works without them.

#### 5.2.1 What needs CloudKit (irreplaceable user data)

These slices don't re-derive from anywhere — losing them on reinstall is real data loss. All five below are **mirrored** (RELEASE) via `.cloudKitMirroredFileStorage`:

| `@Shared` key | Status | Why irreplaceable |
|---|---|---|
| `currentTank` | mirrored | In-progress tank state — water logs, creature name + species, day counter; cannot be reconstructed |
| `hydrationLog` | mirrored | Complete hydration history; written at log time, never derived |
| `galleryRecords` | mirrored | Lifetime creature roster, names, per-tank stats — the user's emotional payload |
| `daysActive` | mirrored | Set of calendar days with tracked activity; drives the "Days active" stat |
| `lifetimeTanksStarted` | mirrored (moved appStorage → file) | Tank-ordinal counter; loss would reset the §3.7.1 difficulty ramp |

`userSettings` (quiet hours, units, notification toggles) and `soundEnabled` are user *preferences* that are **not yet mirrored** (a follow-up). They're local appStorage today; losing them on reinstall just resets preferences, not progress.

#### 5.2.2 What does NOT need CloudKit (Apple-owned sources of truth)

These re-derive automatically from sources Apple already ties to the user's Apple ID — no mirroring needed, redundant work if we did:

| `@Shared` key | Source of truth | Behavior on reinstall |
|---|---|---|
| `currentLifetimeSteps` | HealthKit | Reads from HealthKit on first auth-grant after reinstall — cumulative count is accurate |
| `iapEntitlements` | StoreKit | Restored via `Transaction.currentEntitlements` and the always-visible "Restore Purchases" button (FEATURES.md §3.16, §3.17) |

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
- **No public DB, no shared DB.** Pixfin has no social surface (FEATURES.md §1) — only the user's private DB is touched.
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

**Each archived tank is a ~1 KB JSON record** (theme ID, journey ID, creature name + species, completion stats, randomization seed, plus an always-empty `decorPlacements` slot — decor deferred per FEATURES.md §3.13). **The gallery cell renders only the matured creature sprite at ~80×80 px against a theme-tinted backdrop, drawn from the bundled sprite atlas — never persisted as an image asset.** Full tank scene composition happens only on demand inside `CreatureDetailView` (per FEATURES.md §3.9), gated behind a tap.

**Journeys follow the same by-id rule.** `Tank.journeyID` and `GalleryRecord.journeyID` are stable string references; the actual `Journey` / `Keyframe` / `ParticleConfig` data lives in `BundledJourneyRepository`'s in-app catalog (see FEATURES.md §3.8.1). A "re-render this tank" path inside `CreatureDetailView` reads the journey at render time from the catalog, so a v1.2 visual upgrade to the same journey id automatically benefits older archived tanks without any user-storage churn. The tradeoff is the **permanent registry rule**: once a journey ships and a tank references it, the catalog entry must remain in the bundle forever (retire by flipping `isPremium`, never by deleting). Catalog entries are tiny — eight v1 journeys are ~2 KB total — so the bundle-size cost of permanence is negligible.

**Per-tank bar density is snapshotted, not derived.** `Tank.waterSegmentsPerBar` (= the species's growth-stage count **minus one** — one segment per stage transition, so the bar fills exactly when the creature reaches its terminal stage) and `Tank.stepsSegmentsPerBar` (= the journey's segment count) are captured into the `Tank` at creation and immutable for the tank's life. The same fields live on `GalleryRecord`. The reason is the same as for `journeyID`: the bundled catalog can ship revisions (e.g., v1.2 ships a 6-stage jellyfish where v1.0 had 5), but the user's in-flight tank — and any archived gallery record — must keep rendering through the segment density it was created with. Recomputing `species.stageCount - 1` at render time would change the segment count of a tank mid-flight whenever the catalog ships a stage revision, breaking the user's bar UI. Snapshotting the count locks the contract.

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

- **Single source of truth — ids, verbatim.** `Species.id` and `GrowthStage.id` are both **kebab-case and used as-is** — no transform, no `imageAssetName` override (that field was removed). The id *is* the asset prefix, the folder name, the localization-key segment, and the analytics value, spelled identically everywhere: `goldfish`, `octopus`, `gulper-eel`, `blue-tang`, and stages `hatchling`, `sub-adult`, `young-medusa`, `glass-eel`.
- **Three asset kinds**, one folder per species — `Sources/SharedUI/Resources/Assets.xcassets/<id>/`:
  - `<id>-hero` — stylized "card" image (Encyclopedia cell + detail, species picker, gallery, share). One per species.
  - `<id>-<GrowthStage.id>` — one growth-stage sprite per stage, for the SpriteKit tank scene.
  - `<id>-photo` — real-world photograph for the Encyclopedia educational layer (§3.14). Shipped for all 14 species.
  - `hero` and `photo` are **reserved tokens** — no growth-stage id uses them, so a stage sprite never collides with the card/photo. Example: `gulper-eel` + stage `sub-adult` → imageset `gulper-eel-sub-adult` in folder `gulper-eel/`. The betta is `betta` everywhere (`betta-hero`, `betta-hatchling`, …); the old `siamese-fighting-fish` prefix is gone.
- **Location rationale — `SharedUI`, not a feature bundle.** Not the app target's `App/Resources/Assets.xcassets` (icon / launch / global tokens only, §4.1), not a feature bundle (a leaf like `Encyclopedia` is unreachable from `Tank` / `Gallery` / Widget / Watch). `SharedUI` sits just above `Models` in the DAG, so every consumer — `CreatureSimulation`'s scene, `Gallery`, Widget, Watch, and `Encyclopedia` (which depends on `SharedUI`) — resolves through `SharedUI`'s `Bundle.module`. The hero cards were consolidated out of `Encyclopedia`'s catalog into `SharedUI` for exactly this reason.
- **Single *universal* idiom** image (no @1x/@2x/@3x buckets), transparent background, mode-invariant (per the §3.4 audit exception — excluded from the Light/Dark requirement).
- **Resolver — `SharedUI`.** `Species.assetName(_ kind: CreatureImageKind)` (`CreatureImageKind` = `.hero | .photo | .stage(GrowthStage)`) is the single place that builds the name; `Species.image(_:) -> Image?` and `uiImage(_:) -> UIImage?` resolve it against `SharedUI`'s `Bundle.module`, returning `nil` when the imageset hasn't shipped so the caller falls back to `symbolPlaceholder`. `CreatureSpriteAtlas.spriteImage(for:stage:)` just delegates to `uiImage(.stage(_:))`. `SharedUITests` and `AppDependenciesTests/CreatureSpriteResolutionTests` assert every shipped species resolves every stage.
- **Ids are frozen post-ship.** `Species.id` / `GrowthStage.id` are snapshotted by value into persisted `Tank` / `GalleryRecord`s and emitted as analytics parameter values, so they obey the same permanent-registry rule as `Journey.id` — never change an id once a species ships. The kebab spelling was finalized pre-launch so it never has to.
- **v1.0 status:** all 14 species ship the complete asset set under `SharedUI/Resources/Assets.xcassets/<id>/` — each has its full growth-stage sprite set (3–7 stages, biology-grounded per species per FEATURES.md §3.8.1), a `-hero` card, and a `-photo`. The `symbolPlaceholder` resolver fallback (§5.3.1 resolver bullet) is now a defensive path no shipped species hits.
- **Generation pipeline:** stage sprites are produced via GPT Image 2 (see project memory `feedback_gpt_image_2_for_stage_sprites.md` — NOT the Flux/LoRA path), background-cleaned, and dropped into `…/Assets.xcassets/<id>/<id>-<token>.imageset/` under the exact contract name. No code change needed when assets land.

### 5.4 If we outgrow file-based storage

For collections that get genuinely large (multi-year hydration history, hundreds of completed tanks), the upgrade path is [`sharing-grdb`](https://github.com/pointfreeco/sharing-grdb) — Point-Free's SQLite-backed integration with `swift-sharing`. Same `@Shared` API, SQLite under the hood. **Not in v1.** Pixfin's data volumes don't justify it yet — per §5.3's metadata-only rule, even 30 years of paid-user tanks is < 5 MB, deep inside file-storage's comfort zone.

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

**Background delivery:** uses `HKObserverQuery` + `enableBackgroundDelivery`. The observer fires an `Effect` that updates the shared state; that change fans out to the widget (via `WatchSyncFeature`, §7) and a milestone push if a threshold was crossed.

---

## 7. Widget pipeline

The home-screen widget is the **`Widgets` package target** (`TankWidget` + `TankWidgetProvider` + `TankWidgetView`), mounted by the thin `Widget/` Xcode extension's `@main WidgetBundle`. It does **not** run the live SpriteKit scene or the `TankFeature` reducer — it renders a static snapshot, deriving bars / stage / day from `ProgressionBudgets` exactly as the home tab and watch complication do, so the surfaces can't drift.

**Six families:** system small / medium / large plus the three lock-screen accessory families (circular / rectangular / inline), all from one `Widget` switching on `widgetFamily`.

**Data — a cached snapshot file, not `@Shared` directly.** The widget is a separate process. Rather than re-read and re-derive the gameplay `@Shared` slices, the app writes the **same fully-computed `WatchTankSnapshot` it pushes to the watch** to an App Group file (`widget-snapshot.json`), and the widget just renders it — one projection feeds both glance surfaces, so they can't drift, and the widget never duplicates the progression math. An App Group file is cross-process in DEBUG and Release alike:

```
WatchSyncFeature  (app — on every @Shared change, §2.5's `distribute`)
    ↓  WatchTankSnapshot.make(...)
    ↓  WidgetSnapshotStore.save(...)  +  WidgetCenter.reloadAllTimelines()
App Group file (widget-snapshot.json)
    ↓
TankWidgetProvider.getTimeline  (widget process)
    ↓  re-derives day / today fields for the entry's date (now + next local midnight)
TankWidgetView  → creature sprite (bundled SharedUI atlas, §5.3.1) + bars over the theme gradient
```

`WidgetSnapshotStore` (`AppDependencies`) is the iOS-widget analogue of `WatchSnapshotStore` (§2.5). Widget renders are static images, not live SpriteKit — same art, different render path.

**Tap-through + adoption analytics.** Each family carries a `.widgetURL` (`pixfin://widget?family=…`, built by `WidgetDeepLink`; the `pixfin` scheme is registered in `App/Info.plist`). The app handles the tap via `RootView.onOpenURL` → `RootFeature` → `AppFeature`, which surfaces the Tank tab and records `widget_opened { family }`. Separately, `AppFeature` queries `WidgetInfoService` (`WidgetCenter.getCurrentConfigurations`, §2.4) on launch and records `widget_active { widget_count, widget_families }` when ≥1 widget is placed.

---

## 8. Monetization (subscriptions only)

| | |
|---|---|
| Framework | StoreKit 2 |
| Wrapper | `StoreKitClient` TCA dependency |
| Products | `pixfin.subscription.yearly` (auto-renewing), `pixfin.subscription.monthly` (auto-renewing), `pixfin.lifetime` (non-consumable) |
| Free trial | 7-day intro offer on the yearly subscription |
| Receipt validation | On-device (StoreKit 2) — no server |
| Restore purchases | Always-visible button in Settings + on the paywall |

**Three products in v1** (per FEATURES.md §4): two auto-renewing subscriptions and one non-consumable Lifetime tier ($79.99). Lifetime is registered as a non-consumable and never expires; entitlement state for lifetime buyers is `.lifetime` (no `renewsOn` date).

**No advertising.** Pixfin is permanently ad-free for free and paid users alike (per FEATURES.md §4 and §5 principle 6). This means:

- **No AdMob, no ad-network SDK, no IDFA access.** Removes the entire `ASIdentifierManager` surface.
- **No ATT prompt.** Apple requires ATT only when an app accesses IDFA or shares user/device data with third parties for advertising — Pixfin does neither.
- **No UMP / Google consent SDK.** UMP exists to serve ad-network consent flows; without ads we don't need it.
- **No `AdsClient` dependency.** Removed from §2.4.
- **App Store Privacy Nutrition Label declares "Data Not Used to Track You"** — strongest possible privacy posture.
- **One less Settings entry.** No "Tracking & Ads" row needed (per FEATURES.md §3.17).

**Consequences for the IAP funnel:** the "remove ads" lever doesn't exist, so subscription pitches lean on premium themes, all-encyclopedias access, expanded paid-tier species roster (10 marine creatures vs free's 3 fish), and unlimited gallery (per FEATURES.md §4 "What subscription unlocks"). The full advanced `InsightsView` (per-tank breakdowns, day-of-week heatmap, personal records, water+steps cross-correlation) and the original personality archetype system were both considered as additional paid levers for v1.0 but deferred to v2 backlog (§6.8 / §6.9) — the basic weekly stats screen still ships in v1 as a free-tier surface, the v2 `InsightsView` is the layered-on paid upsell. The existing paid levers carry the v1 value proposition.

---

## 9. Push notifications

- **Local only.** No server, no push certificates, no backend.
- `NotificationsClient` schedules milestone notifications when reducers detect threshold crossings (e.g., "tank 100% complete").
- All notifications user-toggleable per category (`milestones`, `dailyReminders`, `streakAlerts`).
- Reducer schedules → `UNUserNotificationCenter` → fires when triggered.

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
- Snapshot tests run across **iPhone + iPad size classes** AND **light + dark color schemes** (per FEATURES.md §3.18 and STACK.md §3.4) — full device-mode matrix per view

**No real network in tests.** Everything is local + mocked.

### 10.1 End-to-end UI tests — XCUITest

Full-app UI tests run on the **iOS Simulator** via **XCUITest** — an Xcode UI Testing Bundle target, `PixfinUITests/`. This is the third testing layer: `TestStore` covers reducer *logic*, snapshot tests cover *rendered* views in isolation, and XCUITest drives the **real, fully-composed app** end-to-end through the iOS **accessibility tree**. The per-feature *authoring* conventions (the `AccessibilityID` registry, what to tag, scenario coverage) live in [CONVENTIONS.md](CONVENTIONS.md) §13.5.

- **Target + test plan.** `PixfinUITests` is an Xcode target (not an SPM `.testTarget`), bundle id `app.rjlabs.pixfin.uitests`, xcconfig-driven like every other target. It runs under its own plan, `Tests/UITests.xctestplan` — a *second* plan on the Pixfin scheme, with `AllTests` (the fast unit/snapshot plan) staying default. **Run via Product → Test Plan → UITests, then ⌘U.** Keeping UI tests in their own plan keeps the slow, simulator-bound suite out of the fast feedback loop.
- **It builds the app.** XCUITest builds + launches the app under test itself (`TEST_TARGET_NAME = Pixfin`), so a run always reflects the current Debug source — no stale-install footgun.
- **SpriteKit is invisible.** The `TankScene` is custom-drawn (not in the accessibility tree), so the creature / water / steps bars can't be asserted directly — expose the SwiftUI controls *overlaying* the scene with identifiers, or assert via a screenshot. The scene animates forever; never wait on it settling.
- **Determinism — the DEBUG launch hooks.** Two complementary mechanisms:
  - **`UserDefaults` flags → the argument domain, with one catch.** `-flag NO` in `launchArguments` lands in `NSArgumentDomain` (the highest-precedence `UserDefaults` domain `@Shared(.appStorage(...))` reads) and resolves to the flag's **`false` default** reliably — no app code. But it **can't coerce a Bool `true`** (the string `YES` doesn't round-trip back into a Bool), so forcing a flag *off* is argument-domain, forcing it *on* is app-side. Onboarding forces `hasSeenOnboarding=false` (first-launch) this way.
  - **App-Group state + Bool-`true` → `UITestLaunchArgument`.** The argument domain can't reach the file-backed App-Group slices (`currentTank`, `lifetimeTanksStarted`, `iapEntitlements`). `UITestLaunchArgument` (in `SharedUI`, the contract both sides share) names the DEBUG flags; `AppLaunch.bootstrap()` applies them before `RootFeature` reads anything: `completeOnboarding` (direct `hasSeenOnboarding = true`), `resetTankState` (clear the tank slices → empty Tank), `premiumEntitlement` (unlock premium). More flags (e.g. hiding the DEBUG step buttons) slot in the same way. `PixfinUITestCase.launch(onboardingSeen:resetTankState:premium:)` wraps the flag-setting test-side.
  - **Premium — seed *and* swap the mock.** `premiumEntitlement` seeds `@Shared(.iapEntitlements) = .lifetime` immediately (no "not premium" frame) **and** `prepareDependencies`-swaps `MockSubscriptionServicePaidLifetimeTier`, so `AppFeature`'s async StoreKit reconcile re-derives `.lifetime` rather than overwriting the seed with the simulator's empty `currentEntitlements`. (`prepareDependencies` must run *first* in `bootstrap`, before any `@Dependency` resolves.)
  - **DEBUG mocks the system-permission services.** `MockHealthKitService` + `MockNotificationsService` (the `#if DEBUG` `liveValue`s, §2.4) return `true` from `requestAuthorization()` with **no OS dialog** — the live dialogs are non-deterministic (their outcome lives in system TCC state), so any test tapping a real permission CTA depends on the mock.
- **Target deps + shared helpers.** The target links only **`SharedUI`** (for `AccessibilityID` *and* `UITestLaunchArgument` — the app↔test contract) and **`Models`** (domain enums like `SpeciesTheme`) — nothing else from the app. Selectors are the type-safe constants (`app.buttons[AccessibilityID.Onboarding.conceptNext]`), so a renamed value is a *build error*, not a silent mismatch. Repetitive plumbing lives in a base **`PixfinUITestCase`** (owns the `XCUIApplication`, the deterministic `launch(...)`, `tapButton` that scrolls-into-view) — **not** `AppTesting`, which is in-process `withDependencies` support for unit/snapshot tests that a black-box UI target can't use.
- **Accessibility audit available.** XCUITest can run `try app.performAccessibilityAudit()` per screen (contrast / hit-target / clipping / Dynamic Type) — a check no black-box runner offers. (Currently off on onboarding pending a contrast triage.)
- **VoiceOver is verified manually.** XCUITest reads the accessibility *tree* (confirming labels / identifiers exist and controls are reachable) but runs with VoiceOver **off** — it can't check the VoiceOver *experience* (heading navigation, focus movement on screen change, spoken order). Audit those with the **Accessibility Inspector** (Xcode → Open Developer Tool) and on-device VoiceOver; the authoring conventions are in [CONVENTIONS.md](CONVENTIONS.md) §6.9.

---

## 11. Observability

| | |
|---|---|
| Analytics | TelemetryDeck (privacy-respecting, GDPR-friendly, free tier) |
| Crash reporting | Sentry (free tier) |
| Logging | `OSLog` with subsystem `app.rjlabs.pixfin` |
| Performance | Instruments + MetricKit for production telemetry |

**TelemetryDeck setup:** the SDK is initialized by the live `AnalyticsService` (in the `Analytics` target) through a `TelemetryDeckAnalyticsProvider`, which forwards each `AnalyticsCommand` as a TelemetryDeck signal (events by id, screens funnelled through one `screen_view` signal). It runs on both the iOS app and the watch app (each builds `Analytics`; the watch fires a `watch` screen view and a `watch_log_delivered` event). The app id is defined once as `TELEMETRYDECK_APP_ID_PROD` in `Shared.xcconfig`; each target's `Release.xcconfig` sets `TELEMETRYDECK_APP_ID = $(TELEMETRYDECK_APP_ID_PROD)`, while `TELEMETRYDECK_APP_ID` is empty by default. It's bridged into each target's `Info.plist` as `TelemetryDeckAppID` and read at runtime. Debug builds register only the `ConsoleAnalyticsProvider` and never start TelemetryDeck; Release starts it only when the id is present. The app id is a public client identifier embedded in the binary, not a secret.

**Sentry setup:** crash reporting is started at launch by `CrashReporter.start()` (in `AppDependencies`), invoked on iOS via `AppLaunch.bootstrap()` (the `Root` product, from the `UIApplicationDelegate`) and on watchOS via `WatchLaunch.bootstrap()` (the `WatchUI` product, from `PixfinWatchApp.init()`) — each app target links only its top package product, so the entry points never import the SDK directly. The production DSN is defined once as `SENTRY_DSN_PROD` in `Shared.xcconfig` (assembled with a `$(SENTRY_DSN_SLASH)` variable because xcconfig treats a literal `//` as the start of a comment); each target's `Release.xcconfig` sets `SENTRY_DSN = $(SENTRY_DSN_PROD)`, while `SENTRY_DSN` is empty by default so Debug builds never report. It's bridged into each target's `Info.plist` as `SentryDSN` (the app and watch each ship a partial Info.plist for the key) and read at runtime. `sendDefaultPii` is off and HealthKit data is never sent. The DSN is a public client ingestion key, not a secret.

**Privacy stance:**
- No PII collected. Ever.
- Analytics events are anonymous and aggregated (`tank_completed`, `iap_purchased`, etc.).
- App Tracking Transparency: not required (no IDFA usage).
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

Pinned in the root `Package.swift` and made available to internal targets that declare them as dependencies (e.g., every feature target depends on `ComposableArchitecture`; the `Analytics` target depends on TelemetryDeck via its live `AnalyticsProvider`; `AppDependencies` depends on Sentry (gated to iOS + watchOS via a platform condition)):

| Package | Purpose |
|---|---|
| [pointfreeco/swift-composable-architecture](https://github.com/pointfreeco/swift-composable-architecture) | TCA framework |
| [pointfreeco/swift-sharing](https://github.com/pointfreeco/swift-sharing) | Persistence + cross-target shared state (`@Shared`) |
| [pointfreeco/swift-snapshot-testing](https://github.com/pointfreeco/swift-snapshot-testing) | Snapshot tests |
| [pointfreeco/swift-dependencies](https://github.com/pointfreeco/swift-dependencies) | Dependency injection (TCA dep) |
| [TelemetryDeck/SwiftSDK](https://github.com/TelemetryDeck/SwiftSDK) | Analytics |
| [getsentry/sentry-cocoa](https://github.com/getsentry/sentry-cocoa) | Crash reporting |

**No Firebase. No AdMob. No ad-network SDK of any kind.** Pixfin is permanently ad-free (per FEATURES.md §4 and §5 principle 6), so the entire Google Mobile Ads + UMP + ATT surface is omitted from the dependency graph.

---

## 14. Security posture

- **Keychain** for any sensitive data (none expected in v1; placeholder for future auth).
- **App Transport Security**: enforced default (HTTPS only).
- **Third-party SDKs are minimized:** TelemetryDeck (anonymous analytics) and Sentry (crash reporting). No advertising SDKs, no social SDKs, no Firebase, no third-party authentication.
- **No advertising, no tracking, no IDFA access.** Pixfin is permanently ad-free (per FEATURES.md §4). No AdMob, no UMP, no ATT prompt. App Store Privacy Nutrition Label declares "Data Not Used to Track You."
- **No remote configuration.** All app behavior is hardcoded in the binary. No remote feature flags, no remote A/B tests, no remote kill switches. Eliminates network-dependent config-failure modes, reduces attack surface, and keeps the app fully functional offline. Behavior changes ship via App Store updates only.
- **HealthKit data is never sent to analytics, crash reporting, or any other third party.** Stays on-device or in the user's own iCloud (CloudKit private database).
- **IAP receipts**: validated on-device via StoreKit 2 — no receipt-validation server.

---

## 15. Open questions / decisions to revisit

- [x] **In-app review prompt timing** (RESOLVED): fire `SKStoreReviewController.requestReview()` after the user's first tank completion AND ≥3 active days since install. Debounce to play after the gallery save animation completes — don't interrupt the celebration moment. Subsequent prompts: at the 5th tank completion (≥30 active days since install), then on the 1-year install anniversary. Apple rate-limits to 3 prompts per 365-day window automatically.

- [x] **CloudKit sync** (DONE): implemented, verified on a real device, and the `MirroredValue` schema is deployed to Production. The five irreplaceable slices (`currentTank`, `hydrationLog`, `galleryRecords`, `daysActive`, `lifetimeTanksStarted`) mirror to the user's private DB in RELEASE and restore on launch; DEBUG persists the same slices locally. See §5.2 for the implementation. Open follow-ups: continuous account observation + a sync-status UI (both optional polish), and mirroring `userSettings` / `soundEnabled`.

---

## 16. Release automation (fastlane)

TestFlight builds are cut by a single **fastlane** lane — `fastlane beta` — that bumps the build number, commits it, archives a Release build, and uploads to App Store Connect. It is **local and on-demand**: there is no CI server, so the solo-dev workflow runs it from the project root when a build is ready. fastlane is installed via **Homebrew** (`brew install fastlane`), which bundles its own modern Ruby — independent of the deprecated macOS system Ruby — so it stays current and runs simply as `fastlane beta`.

### 16.1 The `beta` lane

Four steps, in order (`fastlane/Fastfile`):

1. **Bump** `CURRENT_PROJECT_VERSION` in `App/Configs/Shared.xcconfig` by 1.
2. **Commit** only that file, message `Bump build number to <N>`.
3. **Build** a Release archive — `build_app` with `export_method: "app-store"`, `clean: true`, scheme `Pixfin`, workspace `RJLabs.iOS.Pixfin.xcworkspace`.
4. **Upload** to TestFlight — `upload_to_testflight`, `skip_waiting_for_build_processing: true` (uploads and returns; App Store Connect finishes processing in the background).

The lane is **release-only — it does not run the test suite** (TestStore / snapshot / XCUITest stay in Xcode per the dev workflow, §10). The order is bump→commit→build→upload by design: the commit records exactly what shipped. A build or upload failure *after* the commit just means the next run bumps again — build-number gaps are harmless to TestFlight.

> **Directory gotcha (encoded in the Fastfile).** fastlane runs lanes with the working directory set to the `fastlane/` folder, *not* the repo root. Raw `File` / `git` paths — the xcconfig edit and `git_commit` — are resolved against the project root (the `fastlane/` parent) via a `project_root` helper; only gym's auto-detected workspace is repo-root-relative for free.

### 16.2 Build number lives in the xcconfig — every Apple target inherits it

The build number is **`CURRENT_PROJECT_VERSION` in `App/Configs/Shared.xcconfig`**, not the pbxproj or an `Info.plist` — so the stock `increment_build_number` / agvtool actions don't apply, and the lane edits the xcconfig text directly. Every Apple target (**App, Widget, Watch, WatchWidget**) declares `CURRENT_PROJECT_VERSION = $(CURRENT_PROJECT_VERSION)` in its pbxproj build settings, inheriting that one shared value, so all four `CFBundleVersion`s move together on every bump.

**This is load-bearing for upload.** App Store Connect rejects a build whose app-extension `CFBundleVersion` differs from its parent app's — *"The CFBundleVersion of an app extension ('1') must match that of its containing parent app ('9')."* A target left at Xcode's hardcoded default (`CURRENT_PROJECT_VERSION = 1`) breaks this, because a pbxproj value overrides the xcconfig. (`WatchWidget` shipped with that default and had to be pointed back at `$(CURRENT_PROJECT_VERSION)`.) The `PixfinUITests` target intentionally stays at `1` — a test bundle is never embedded or uploaded, so it can't trip the check.

### 16.3 Auth — App Store Connect API key, no secrets in the repo

Upload authenticates with an **App Store Connect API key** — a *team* key with the **App Manager** role (least privilege that still covers build upload + TestFlight management). The lane (`app_store_connect_api_key`) reads three values from the environment:

| Env var | Value |
|---|---|
| `ASC_KEY_ID` | key id (also the `.p8` filename suffix) |
| `ASC_ISSUER_ID` | issuer id (top of the API Keys page) |
| `ASC_KEY_FILEPATH` | absolute path to `AuthKey_<id>.p8` |

They're supplied through a **gitignored `fastlane/.env`**, which fastlane auto-loads every run — no `export` needed. The `.p8` itself lives **outside the repo** (`~/.appstoreconnect/`); `.gitignore` additionally covers `*.p8` and `.env` as a backstop. No credential is ever committed, consistent with §14's secrets posture. (Apple-ID auth is the documented fallback in the Fastfile header.)

### 16.4 Files + environment

| File | Role |
|---|---|
| `fastlane/Fastfile` | the `beta` lane + the `bump_build_number!` / `project_root` helpers |
| `fastlane/Appfile` | `app_identifier` = `app.rjlabs.pixfin` (the Release bundle id) |
| `fastlane/.env` | gitignored credentials (Key ID + key path pre-filled; Issuer ID pasted in) |

**Install:** `brew install fastlane`. Homebrew's formula bundles its own Ruby 3.x, so fastlane stays on the latest release and is independent of the deprecated macOS system Ruby (2.6) — no Bundler, no Gemfile.

---

## 17. Source

This stack reflects:
- TCA architecture mandate (user requirement, 2026-04-25)
- Feature requirements documented in `FEATURES.md`
- iOS dev experience profile (10 years Swift, senior level — per user memory)
- Design principles in §5 of `FEATURES.md`

Update this document whenever an architectural decision changes — don't let it drift from the actual codebase.
