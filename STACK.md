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
| **Build config** | `xcconfig` files per environment (Debug, Release, Beta) |

We accept the audience trade-off of an iOS 26 floor in exchange for design fidelity. Liquid Glass is a non-negotiable requirement — the entire UI assumes it. No fallback chrome for older iOS versions, no `if #available` branches around glass surfaces.

---

## 2. Architecture — TCA

The entire app is organized as a tree of TCA reducers. No MVVM, no controllers — every feature is a `Reducer`, `State`, `Action` triple.

### 2.1 Why TCA for Pixfin
- **Testability** — `TestStore` covers reducer logic deterministically without UI. Critical for HealthKit + IAP flows where manual testing is painful.
- **Composition** — phone, watch, and widget targets all consume the same feature reducers. Write once, mount in three contexts.
- **Effect management** — HealthKit background delivery, StoreKit transactions, push notifications all flow through `Effect` and `@Dependency`, so they're swappable in tests.
- **Shared state** — `@Shared` property wrapper makes user data (tank state, hydration log, settings) trivially synchronized between app + widget + watch.

### 2.2 Feature tree (planned)

```
AppFeature (root)
├── TankFeature                  // main aquarium scene
│   ├── FishSimulationFeature    // SpriteKit bridge state
│   ├── ProgressionFeature       // metric → growth rules
│   └── FishDetailFeature        // tap-a-fish sheet: name, personality, "did you know?"
├── WaterLogFeature              // manual water entry + reminders
├── HealthSyncFeature            // HealthKit read/write coordinator
├── GalleryFeature               // completed tank archive
├── ThemePickerFeature           // tank theme picker (subscriber-gated for premium themes)
├── DecorStoreFeature            // decor catalog + drag-to-place inside tank
├── EncyclopediaFeature          // browsable species reference (educational layer)
├── SettingsFeature              // permissions, units, notifications
├── OnboardingFeature            // permission sequence
└── PaywallFeature               // subscription purchase + restore
```

Each top-level `*Feature` is its own folder under `Features/` in the app target (see §4). Sub-features (`FishSimulationFeature`, `ProgressionFeature`, `FishDetailFeature`) live inside their parent feature's folder.

### 2.3 Shared state (`@Shared`)

These slices live in `@Shared` and are used by phone, widget, and watch:

| Key | Type | Persistence |
|---|---|---|
| `currentTank` | `Tank` | `.fileStorage` (App Group) |
| `hydrationLog` | `[HydrationEntry]` | `.fileStorage` (App Group) |
| `userSettings` | `UserSettings` | `.appStorage` |
| `iapEntitlements` | `Entitlements` | `.appStorage` |

App Group identifier: `group.app.rjlabs.pixfin` (so widget + watch can read).

### 2.4 Dependencies (`@DependencyClient`)

Every side effect is a `@DependencyClient` so it can be swapped in tests.

```
HealthKitClient        // reads steps, sleep, mindful minutes; writes water
NotificationsClient    // schedules milestone alerts
StoreKitClient         // subscription transactions, entitlement checks
CloudSyncClient        // CloudKit sync coordinator
HapticsClient          // milestone celebrations
AnalyticsClient        // privacy-respecting events
```

All live under `Dependencies/` with `Live`, `Preview`, and `Test` implementations colocated per file.

---

## 3. UI layer

| Use case | Framework |
|---|---|
| App chrome (lists, settings, forms) | SwiftUI with Liquid Glass materials |
| Tank scene (animated fish, water, plants) | SpriteKit, embedded via `SpriteView` under Liquid Glass chrome |
| Widget | SwiftUI + WidgetKit (iOS 26) |
| Lock screen widget | SwiftUI accessory family |
| Watch app | SwiftUI on watchOS 26 |
| Watch complications | WidgetKit on watchOS 26 |

### 3.0 Design principles (non-negotiable)

- **Strict Human Interface Guidelines compliance.** Native components first; custom UI only when Apple has no equivalent. No reskinned navigation bars, no custom tab bars, no fighting the OS conventions.
- **Liquid Glass throughout.** All chrome surfaces use Apple's translucent material from iOS 26 — sheets, toolbars, tab bars, popovers, alerts. Concentric corner radii respected everywhere. Don't fight the glass aesthetic with hard-edged custom panels.
- **No design system reinvention.** SwiftUI's built-in `Material`, `Shape`, type ramp, color tokens, and animation curves. Pixfin's identity lives inside the SpriteKit aquarium scene; everything around it is stock iOS that users immediately recognize.
- **HIG over personal taste.** When a design choice conflicts with the HIG, the HIG wins. Enforced in code review (even solo) and on TestFlight via the "does this look like a stock Apple app with a custom scene?" smoke test.
- **No competing visual languages.** The aquarium scene uses pixel art; the chrome uses Liquid Glass. They coexist by living in clearly separate visual zones — pixel art never bleeds into navigation, glass never bleeds into the tank.

### 3.1 Tank rendering pipeline

```
TankFeature.State
    ↓ (TCA observation via @ObservableState)
TankSceneView (SwiftUI wrapper)
    ↓ (SKScene update at 60fps tick)
TankScene (SpriteKit)
    ↓ (renders fish nodes, plant sprites, water shader)
GPU
```

The SKScene reads the latest TCA state via a `WeakStoreReference` and updates node positions/animations on each `update(_:)` tick. State changes flow one-way: TCA → SpriteKit. Touch events flow up: SpriteKit → store action.

### 3.2 Animation discipline
- Fish: sine-wave body curvature, ~10-12fps simulation tick (lower than render rate, smoother visually)
- Plants/coral: keyframe stages with interpolated transitions
- Water: shader-based ripple via `SKShader`
- Avoid `CADisplayLink` — let SpriteKit own the render loop

### 3.3 Localization

- **Format:** String Catalog files (`.xcstrings`) — Xcode 15+ format. iOS 26 minimum means no legacy `.strings` / `.stringsdict` fallback is needed; we use String Catalogs exclusively.
- **Files at app target root** (under `Localization/`):
  - `Localizable.xcstrings` — all general user-facing strings (UI labels, button titles, accessibility labels, error messages)
  - `InfoPlist.xcstrings` — Info.plist permission descriptions, app display name, all `NS*UsageDescription` strings (HealthKit + Notifications)
- Per-feature catalogs added **only** if a feature has a large dedicated string surface. Likely candidates: `Encyclopedia.xcstrings` (hundreds of "did you know?" facts), `Decor.xcstrings` (catalog item names + descriptions). Default to a single `Localizable.xcstrings` until size justifies splitting.
- All user-facing strings flow through `String(localized:)` (Swift) or `LocalizedStringKey` (SwiftUI) — Xcode auto-extracts keys into the catalog on each build
- **Pluralization handled natively** by String Catalog plural variations (e.g., "1 fish" vs "2 fish"). No `.stringsdict` files.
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
  - Sprite atlases (fish, plants, decor) are shared across modes — pixel art is mode-invariant.
  - The scene's **tonal / lighting layer** swaps based on `traitCollection.userInterfaceStyle`: water gradient, light-caustic shader uniforms, and ambient overlay color shift between Light and Dark.
  - `TankScene.didChangeColorScheme(_:)` is invoked from the SwiftUI wrapper via `onChange(of: colorScheme)` to update uniforms without rebuilding the scene tree.
- **Widget timeline** invalidates and rebuilds entries when system appearance changes — `WidgetCenter.shared.reloadAllTimelines()` triggered from `traitCollectionDidChange`.
- **Testing:** `swift-snapshot-testing` captures every reducer's view in both `.light` and `.dark` color schemes. Snapshot diff failures block merge.
- **Pre-launch asset audit:** every `*.colorset` and `*.imageset` in `Assets.xcassets` validated to have both Light and Dark appearance variants. CI script greps for missing entries.

---

## 4. Module structure

**Single iOS app target.** All source files compile together. No internal SPM packages — code is organized by feature folders inside the target. External SPM dependencies (TCA, swift-snapshot-testing, Sentry, TelemetryDeck) are still pulled in at the app-target level, but the Pixfin codebase itself is one target.

### 4.1 Repository layout

```
Pixfin/                              // iOS app target source
├── App/
│   ├── PixfinApp.swift              // @main entry
│   └── AppFeature.swift             // root reducer (composes all features)
├── Features/
│   ├── Tank/
│   │   ├── TankFeature.swift
│   │   ├── TankView.swift
│   │   ├── FishDetailFeature.swift
│   │   └── Views/
│   ├── WaterLog/
│   ├── HealthSync/
│   ├── Gallery/
│   ├── ThemePicker/
│   ├── DecorStore/
│   ├── Encyclopedia/
│   ├── Settings/
│   ├── Onboarding/
│   └── Paywall/
├── Dependencies/
│   ├── HealthKitClient.swift
│   ├── NotificationsClient.swift
│   ├── StoreKitClient.swift
│   ├── CloudSyncClient.swift
│   ├── HapticsClient.swift
│   └── AnalyticsClient.swift
├── Models/
│   ├── Tank.swift
│   ├── Fish.swift
│   └── ...
├── UI/
│   ├── DesignTokens.swift
│   └── SharedComponents/
├── Scene/
│   └── TankScene.swift              // SpriteKit
├── Resources/
│   └── Assets.xcassets
└── Localization/
    ├── Localizable.xcstrings        // user-facing UI strings
    └── InfoPlist.xcstrings          // permission prompts, app name

PixfinTests/                         // unit + snapshot tests
├── Features/
│   ├── Tank/
│   │   ├── TankFeatureTests.swift
│   │   └── __Snapshots__/
│   └── ...
└── Helpers/                         // test fixtures, mock builders

PixfinWidget/                        // widget extension target
PixfinWatch/                         // watchOS target
```

### 4.2 Why a single target
- **Simpler setup** — no per-package `Package.swift` boilerplate, no path-reference juggling
- **Faster initial iteration** — adding a feature is "create a folder, drop in files," nothing else
- **Smaller cognitive surface for a solo dev** — Xcode treats it as one project to reason about
- **Avoids SPM compile-time overhead** that compounds at 15+ internal packages
- **No need to extract until pain appears** — defer modularization until app size or build time actually justifies it

### 4.3 Cross-target file sharing

Watch and Widget extensions are separate targets (Apple requires). Files needed by multiple targets use Xcode **Target Membership** rather than packages.

Common shared files (typical target membership):

| File / folder | iOS app | Widget | Watch |
|---|---|---|---|
| `Models/` (Tank, Fish, etc.) | ✅ | ✅ | ✅ |
| `UI/` design tokens | ✅ | ✅ | ✅ |
| `Features/Tank/TankFeature.swift` (state, action, reducer) | ✅ | ✅ | partial |
| `Scene/TankScene.swift` (SpriteKit) | ✅ | ❌ (widget uses pre-baked atlases) | ❌ |
| `Dependencies/HealthKitClient.swift` | ✅ | ❌ | ✅ |
| `Dependencies/StoreKitClient.swift` | ✅ | ❌ | ❌ |

When a file's target membership keeps growing across all three, that's the signal to extract — but only then.

### 4.4 Internal organization rules (convention, not enforced by Xcode)

- **Features are folders, not packages.** But the discipline still applies:
  - A feature only imports from `Models/`, `UI/`, `Dependencies/`, and external packages
  - **No cross-feature imports.** If `TankFeature` and `WaterLogFeature` need to communicate, the shared concern lifts into `AppFeature` or into `Models/` via `@Shared` state
- **Dependencies are stateless leaves.** No Dependency client imports a feature, ever
- This is self-discipline. The cost of breaking it is technical debt; the cost of enforcing it via SPM is solo-dev velocity. We accept the trade.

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
- **App Group sharing is trivial** — the same `@Shared` key works in app, widget, and watch
- **Testable** — strategies are swappable via `withDependencies` in `TestStore` tests
- **No schema migration ceremony** for simple model changes — `Codable` round-trips handle it
- **Lighter** — no `ModelContainer` lifecycle, no SQLite layer for the data volumes Pixfin needs

### 5.2 Sync strategy

CloudKit sync runs through a custom `SharedKey` strategy that mirrors file-backed records to the CloudKit private database. `CloudSyncClient` exposes sync status (offline indicator, conflict state) to the UI.

For v1, CloudKit sync may be deferred to v1.0.1 — local file storage works immediately, multi-device sync is polish. Decide during prototyping.

### 5.3 If we outgrow file-based storage

For collections that get genuinely large (multi-year hydration history, hundreds of completed tanks), the upgrade path is [`sharing-grdb`](https://github.com/pointfreeco/sharing-grdb) — Point-Free's SQLite-backed integration with `swift-sharing`. Same `@Shared` API, SQLite under the hood. **Not in v1.** Pixfin's data volumes don't justify it yet.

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

**Background delivery:** uses `HKObserverQuery` + `enableBackgroundDelivery`. The observer fires an `Effect` that updates the shared state, which the widget reads on its next timeline reload.

---

## 7. Widget pipeline

Widget extension is its own target, but reuses `TankFeature` reducer to compute the displayed state.

```
WidgetKit timeline provider
    ↓
Reads @Shared currentTank from App Group container
    ↓
Reduces with TankFeature to compute "current visible state"
    ↓
Returns Timeline of TankEntry snapshots (every 15min for next hour)
```

**Constraint:** widget renders are static images, not live SpriteKit. So the widget version of the tank uses pre-baked sprite atlases composed in SwiftUI Canvas. Same art, different render path.

---

## 8. Monetization (subscriptions only)

| | |
|---|---|
| Framework | StoreKit 2 |
| Wrapper | `StoreKitClient` TCA dependency |
| Products | `pixfin.subscription.yearly` (auto-renewing), `pixfin.subscription.monthly` (auto-renewing) |
| Free trial | 7-day intro offer on the yearly subscription |
| Receipt validation | On-device (StoreKit 2) — no server |
| Restore purchases | Always-visible button in Settings + on the paywall |

**Subscriptions only in v1** (per FEATURES.md §4). If a Lifetime escape-hatch is added post-launch based on churn data, register `pixfin.lifetime` as a non-consumable.

**No advertising.** Pixfin is permanently ad-free for free and paid users alike (per FEATURES.md §4 and §5 principle 6). This means:

- **No AdMob, no ad-network SDK, no IDFA access.** Removes the entire `ASIdentifierManager` surface.
- **No ATT prompt.** Apple requires ATT only when an app accesses IDFA or shares user/device data with third parties for advertising — Pixfin does neither.
- **No UMP / Google consent SDK.** UMP exists to serve ad-network consent flows; without ads we don't need it.
- **No `AdsClient` dependency.** Removed from §2.4.
- **App Store Privacy Nutrition Label declares "Data Not Used to Track You"** — strongest possible privacy posture.
- **One less Settings entry.** No "Tracking & Ads" row needed (per FEATURES.md §3.17).

**Consequences for the IAP funnel:** the "remove ads" lever doesn't exist, so subscription pitches lean on premium themes, fish personalities, decor catalog, and advanced stats (per FEATURES.md §4 "What subscription unlocks").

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

**Coverage targets:**
- Every reducer has 80%+ branch coverage
- Every dependency has a `Test` implementation that's deterministic
- Critical user flows (onboarding, first tank, first IAP) get snapshot tests at every breakpoint
- Snapshot tests run across **iPhone + iPad size classes** AND **light + dark color schemes** (per FEATURES.md §3.18 and STACK.md §3.4) — full device-mode matrix per view

**No real network in tests.** Everything is local + mocked.

---

## 11. Observability

| | |
|---|---|
| Analytics | TelemetryDeck (privacy-respecting, GDPR-friendly, free tier) |
| Crash reporting | Sentry (free tier) |
| Logging | `OSLog` with subsystem `app.rjlabs.pixfin` |
| Performance | Instruments + MetricKit for production telemetry |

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
- TCA actions: nested enum, namespaced (`.tank(.fishTapped(id))`, `.alert(.dismissed)`)

### 12.2 File layout per feature

Each feature is a folder inside `Features/`:

```
Features/Tank/
├── TankFeature.swift          // reducer (State, Action, Reducer body)
├── TankFeature+State.swift    // state extension if it gets large
├── TankFeature+Action.swift   // action extension if it gets large
├── TankFeature+Effects.swift  // effect helpers
├── TankView.swift             // SwiftUI entry
└── Views/
    └── ...subviews
```

Tests for that feature live in a parallel structure under `PixfinTests/`:

```
PixfinTests/Features/Tank/
├── TankFeatureTests.swift
└── __Snapshots__/
```

---

## 13. External Swift Packages

Pinned via SPM in `Package.swift`:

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

---

## 16. Source

This stack reflects:
- TCA architecture mandate (user requirement, 2026-04-25)
- Feature requirements documented in `FEATURES.md`
- iOS dev experience profile (10 years Swift, senior level — per user memory)
- Design principles in §5 of `FEATURES.md`

Update this document whenever an architectural decision changes — don't let it drift from the actual codebase.
