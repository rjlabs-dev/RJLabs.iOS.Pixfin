# Maestro end-to-end UI tests

Full-app UI tests for Pixfin, driven through the iOS Simulator with
[Maestro](https://maestro.dev). These complement — they don't replace — the TCA
`TestStore` reducer tests and the `swift-snapshot-testing` view snapshots.

## What Maestro can and can't see

Maestro drives the app through the **iOS accessibility tree**: it finds elements by
visible text, `accessibilityLabel`, or (best) `accessibilityIdentifier`.

- ✅ **Testable:** all the SwiftUI/HIG chrome — onboarding, tab navigation, the
  water-log sheet, Settings, Paywall, Gallery grid, Encyclopedia, Stats, sheets, alerts.
- ⚠️ **Opaque:** the `TankScene` is **SpriteKit** (custom-drawn), so the creature, the
  water/steps bars, and stage transitions are **not** in the accessibility tree. To
  assert on anything inside the scene, expose it via `accessibilityIdentifier` on the
  SwiftUI controls overlaying the scene (quick-add button, day/mood caption, speaker
  toggle, completion CTA), or mirror the needed state into an a11y element.
- ⚠️ **`waitForAnimationToEnd` never settles on a live tank.** The scene renders
  continuously, so Maestro sees perpetual motion and waits the full timeout. Cap it
  (`waitForAnimationToEnd: { timeout: 3000 }`) or gate on render with `assertVisible`
  on a specific element instead.

Use `accessibilityIdentifier` for any control you want to target reliably — text
selectors are brittle (they break on copy edits and won't survive future localization).

## Prerequisites

- **Java 17+** on `PATH`. We installed `openjdk@17` via Homebrew; it's keg-only, so add
  this to your shell profile (e.g. `~/.zshrc`) once:

  ```sh
  export PATH="/opt/homebrew/opt/openjdk@17/bin:$PATH"
  ```

- **Maestro CLI** at `~/.maestro` (the installer also adds `~/.maestro/bin` to PATH for
  new shells). Verify: `maestro --version` → `2.6.1`.
- **Xcode + a booted iOS 26 Simulator** with the Debug app installed. Maestro launches an
  already-installed app — it does **not** build. Build & run from Xcode first.

## App IDs

| Build   | Bundle id (`appId`)        |
|---------|----------------------------|
| Debug   | `app.rjlabs.pixfin.dev`    |
| Release | `app.rjlabs.pixfin`        |

Flows target the **Debug** id, since that's what you run in the simulator.

## Running

```sh
# 1. In Xcode: build & run the app onto a simulator (boots it + installs the app).
# 2. Run a flow against that booted simulator:
maestro test .maestro/smoke/launch.yaml
```

Screenshots from `takeScreenshot` are written to the dedicated `.maestro/screenshots/`
folder (gitignored), never the project root. To author flows interactively against the
live view hierarchy:

```sh
maestro studio        # opens a local web inspector — click elements, copy selectors
```

## Layout

```
.maestro/
├── README.md
├── screenshots/      # takeScreenshot output (gitignored; folder kept via .gitkeep)
└── smoke/
    └── launch.yaml   # launch + screenshot — proves the pipeline works
```

Add a `config.yaml` at this root once there are several flows, so `maestro test .maestro`
runs the whole suite.

## Next flows to build

1. **Onboarding** — `clearState`, tap through the 5 screens, handle the system
   HealthKit + Notifications permission dialogs.
2. **Tab navigation** — assert Tank / Gallery / Settings reachable.
3. **Log water** — open the quick-add sheet, log, assert the count updates.
4. **Paywall** — tap a premium theme → assert the paywall presents → dismiss.

## Determinism notes (worth solving early)

- The app holds rich state (active tank, gallery, entitlements, HealthKit). For reliable
  flows, add a DEBUG launch-argument path that seeds a known scenario — a natural
  extension of the existing `MockGalleryRepository.seed`. Pass args via
  `launchApp: { arguments: ... }`.
- `clearState` clears the app's own container but **may not** clear the **App Group**
  `UserDefaults` (where `hasSeenOnboarding` lives), so onboarding may not re-show. Verify
  before relying on it; a launch-arg reset is the robust alternative.

## Privacy

Maestro sends anonymous usage analytics by default. To opt out (consistent with Pixfin's
no-tracking stance), set `MAESTRO_CLI_NO_ANALYTICS=1` in your shell profile.
