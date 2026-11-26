// swift-tools-version: 6.3
import PackageDescription

let package = Package(
    name: "Pixfin",
    defaultLocalization: "en",
    platforms: [
        .iOS(.v26),
        .watchOS(.v26)
    ],
    products: [
        .library(name: "Models",              targets: ["Models"]),
        .library(name: "SharedUI",            targets: ["SharedUI"]),
        .library(name: "AppDependencies",     targets: ["AppDependencies"]),
        .library(name: "AudioServices",       targets: ["AudioServices"]),
        .library(name: "AppTesting",          targets: ["AppTesting"]),
        .library(name: "Analytics",           targets: ["Analytics"]),
        .library(name: "Onboarding",          targets: ["Onboarding"]),
        .library(name: "Paywall",             targets: ["Paywall"]),
        .library(name: "CreatureCarousel",    targets: ["CreatureCarousel"]),
        .library(name: "Morph",               targets: ["Morph"]),
        .library(name: "Encyclopedia",        targets: ["Encyclopedia"]),
        .library(name: "ThemePicker",         targets: ["ThemePicker"]),
        .library(name: "Gallery",             targets: ["Gallery"]),
        .library(name: "Settings",            targets: ["Settings"]),
        .library(name: "Feedback",            targets: ["Feedback"]),
        .library(name: "TankMemory",          targets: ["TankMemory"]),
        .library(name: "MemoryUI",            targets: ["MemoryUI"]),
        .library(name: "CompletionShare",     targets: ["CompletionShare"]),
        .library(name: "WhatsNew",            targets: ["WhatsNew"]),
        .library(name: "WalkReminders",       targets: ["WalkReminders"]),
        .library(name: "Progress",            targets: ["Progress"]),
        .library(name: "HealthSync",          targets: ["HealthSync"]),
        .library(name: "Progression",         targets: ["Progression"]),
        .library(name: "CreatureSimulation",  targets: ["CreatureSimulation"]),
        .library(name: "TankBackground",      targets: ["TankBackground"]),
        .library(name: "Diver",               targets: ["Diver"]),
        .library(name: "CreatureDetail",      targets: ["CreatureDetail"]),
        .library(name: "Tank",                targets: ["Tank"]),
        .library(name: "AppRoot",             targets: ["AppRoot"]),
        .library(name: "Root",                targets: ["Root"]),
        .library(name: "WatchUI",             targets: ["WatchUI"]),
        .library(name: "WatchComplications",  targets: ["WatchComplications"]),
        .library(name: "Widgets",             targets: ["Widgets"]),
        .library(name: "WidgetGuideUI",       targets: ["WidgetGuideUI"]),
        .library(name: "GlanceShowcase",      targets: ["GlanceShowcase"]),
    ],
    dependencies: [
        // The ~115 MB creature art catalog. A *package* rather than a target so
        // nothing here can reach it except by naming its product deliberately.
        //
        // What keeps it off watchOS is a plain absence, NOT a platform
        // condition: no watchOS target lists this product. Only `Root` (the
        // app), `AppTesting` and `AppDependenciesTests` link it at all, and
        // that list is load-bearing - a resource bundle is copied into every
        // product that links its target, so each new edge here is another
        // ~93 MB shipped. If art ever reappears in a watch or widget bundle,
        // look for a new dependency edge rather than a broken guard.
        //
        // Its own manifest records why a dynamic product does NOT deduplicate
        // the iOS copies, in case that looks like the obvious fix again.
        .package(path: "Packages/CreatureArt"),
        .package(url: "https://github.com/pointfreeco/swift-composable-architecture", from: "1.26.2"),
        .package(url: "https://github.com/pointfreeco/swift-sharing",                 from: "2.10.1"),
        .package(url: "https://github.com/pointfreeco/swift-dependencies",            from: "1.17.2"),
        .package(url: "https://github.com/pointfreeco/swift-snapshot-testing",        from: "1.19.7"),
        .package(url: "https://github.com/PostHog/posthog-ios",                       from: "3.94.3"),
        .package(url: "https://github.com/getsentry/sentry-cocoa",                    from: "9.33.0"),
    ],
    targets: [
        // MARK: Foundation

        .target(
            name: "Models",
            dependencies: [
                .product(name: "Sharing", package: "swift-sharing"),
            ]
        ),

        .target(
            name: "SharedUI",
            dependencies: [
                "Models",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
            ],
            resources: [.process("Resources")]
        ),

        .target(
            name: "AppDependencies",
            dependencies: [
                "Models",
                .product(name: "Dependencies",  package: "swift-dependencies"),
                .product(name: "Sharing",       package: "swift-sharing"),
                // Crash reporting (CrashReporter) runs on the iOS app and the
                // watch app; both link Sentry. Widget/complication extensions
                // build AppDependencies too but never call it (linked, unused).
                .product(name: "Sentry",        package: "sentry-cocoa", condition: .when(platforms: [.iOS, .watchOS])),
            ]
        ),

        // Per-journey ambient loops + creature one-shot sound effects, isolated
        // in their own target so the watch / widget / complication (which link
        // AppDependencies but never play audio) don't bundle the ~8MB of `.m4a`.
        // Tank uses the ambient and reaction sounds. Tank and Onboarding both play the bubble sound.
        // The target depends only on swift-dependencies and resolves audio via `Bundle.module`.
        .target(
            name: "AudioServices",
            dependencies: [
                .product(name: "Dependencies", package: "swift-dependencies"),
            ],
            resources: [.process("Resources")]
        ),

        .target(
            name: "AppTesting",
            dependencies: [
                // Ships the art into every test bundle that links `AppTesting`
                // (21 of the 24), so snapshot suites render real creatures and
                // the sprite-resolution tests can assert the catalog resolves.
                // Test-only, so this never reaches a shipping product.
                .product(name: "CreatureArt", package: "CreatureArt"),
                "Models",
                "SharedUI",
                "AppDependencies",
                "AudioServices",
                "Analytics",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "SnapshotTesting",        package: "swift-snapshot-testing"),
            ]
        ),

        .target(
            name: "Analytics",
            dependencies: [
                "Models",
                // For `ApplicationStateService`, which the background delivery gate
                // in `AnalyticsServiceImpl.flush()` reads. Acyclic: `AppDependencies`
                // depends on `Models` and nothing here, and it is deliberately kept
                // free of TCA - that is the edge this package avoids, not this one.
                // Reusing the protocol beats a second UIApplication read that could
                // drift from its `.inactive`-is-foreground rule.
                "AppDependencies",
                .product(name: "Dependencies",           package: "swift-dependencies"),
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "PostHog",                package: "posthog-ios"),
            ]
        ),

        // MARK: Features

        .target(
            name: "Onboarding",
            dependencies: [
                "Models",
                "SharedUI",
                "AppDependencies",
                "AudioServices",
                "Analytics",
                "TankBackground",
                // The placement page draws the shipped widget view through
                // `TankWidgetShowcase` rather than a drawing of one. `Widgets` is
                // not a feature and links no art catalog, so this edge cannot put
                // another copy of the sprites into any product.
                "Widgets",
                // The reader's companion swims and reacts on the meet and rating pages,
                // and page one's betta swims in the tank its phone shows, through
                // `CreatureShowcaseView`, which runs the tank's own swim and reaction
                // code. It does not link the art catalog either.
                "CreatureSimulation",
                // The placement page puts a watch under its widget tile through
                // `WatchGlanceMockup`, the App Store frame's own, so the two cannot
                // draw different watches. Its one resource, the bezel artwork, only
                // lands in the app, which `Root` already carried it into.
                "GlanceShowcase",
                // The meet page's steps bar, and the tank page one's phone shows, count
                // to a first tank's real budget, `ProgressionBudgets.stepsBudget(forTankOrdinal: 1)`,
                // so the tour cannot promise a number the tank does not ask for. The plan
                // page projects the reader's week the same way, through `StepPace`, which
                // the paywall's prices page shares.
                "Progression",
                // The companion page is the paywall's carousel of every creature,
                // lifted into a target of its own so the tour can draw it without
                // linking the paywall.
                "CreatureCarousel",
                // The reminders page sets the reader's walk reminder through
                // `WalkRemindersFeature.schedule`, the one function that queues a
                // reminder, into the schedule file the reminders sheet keeps, and its
                // picture draws the reminder's own strings. A leaf that presents
                // nothing the tour could present back.
                "WalkReminders",
                // The tour introduces the diving buddy on a page of its own, and shows it
                // peeking in on the building page once the plan is ready. A leaf that
                // presents nothing the tour could present back.
                "Diver",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
            ],
            resources: [.process("Resources")]
        ),

        .target(
            name: "Paywall",
            dependencies: [
                "Models",
                "SharedUI",
                "AppDependencies",
                "Analytics",
                "TankBackground",
                // The first page's carousel, and the chosen creature's disc on the
                // flow's buttons. A leaf presenting nothing.
                "CreatureCarousel",
                // The creatures above the prices swim in `CreatureShowcaseView` and play the
                // tank's own sounds - the flip's and the bubbles' - through the app's
                // sound-effect service, the file named by the reaction itself. Both leaves;
                // Onboarding links them already.
                "AudioServices",
                "CreatureSimulation",
                // Pixfin, who recaps the reader's last tank above the prices. A leaf.
                "Diver",
                // `StepPace`'s daily average, so the walking Pixfin compares above the prices is
                // the reading the tank and the Progress tab state. A leaf.
                "Progression",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
            ],
            resources: [.process("Resources")]
        ),

        // The carousel of every creature, each in a tank of its own: the tour's
        // companion page and the guided paywall's first page, which ask the same
        // question. UI with no reducer - each page owns what a choice means and
        // this draws the row, reports the tap and resolves a creature's place and
        // water. Its own target rather than a corner of `Paywall`, so the tour can
        // draw it without linking a feature it does not present. It does not link
        // `CreatureArt`: its sprites resolve through `SharedUI` at runtime, as every
        // other target's do.
        .target(
            name: "CreatureCarousel",
            dependencies: [
                "Models",
                "SharedUI",
                // The button creature reuses the tank's reaction animations.
                "CreatureSimulation",
                // The bundled species, journey and morph catalogs the roster
                // resolves from.
                "AppDependencies",
                "TankBackground",
            ],
            resources: [.process("Resources")]
        ),

        // A leaf, exactly like `Paywall`: presented by `TankFeature` and
        // depending on no feature target of its own. It deliberately does NOT
        // link `CreatureArt` - an SPM resource bundle is copied into every
        // product that links its target, which is what put a 93 MB catalog in
        // four products at once and broke the watch upload. Sprites resolve
        // through `SharedUI` at runtime instead.
        .target(
            name: "Morph",
            dependencies: [
                "Models",
                "SharedUI",
                "AppDependencies",
                "Analytics",
                // `AppDependencies` is still here despite the sheet reaching no
                // service any more - its one dependency was `morphPurchaseService`,
                // and every morph is free, so there is nothing to price or buy.
                // What keeps the edge is `@Shared(.iapEntitlements)`: the shared
                // keys live in that target, and the sheet still reads the tier to
                // report it.
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
            ],
            resources: [.process("Resources")]
        ),

        .target(
            name: "Encyclopedia",
            dependencies: [
                "Models",
                "SharedUI",
                "AppDependencies",
                "Analytics",
                "TankBackground",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
            ],
            resources: [.process("Resources")]
        ),

        .target(
            name: "ThemePicker",
            dependencies: [
                "Models",
                "SharedUI",
                "AppDependencies",
                "Analytics",
                "TankBackground",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
            ],
            resources: [.process("Resources")]
        ),

        .target(
            name: "Gallery",
            dependencies: [
                "Models",
                "SharedUI",
                "TankBackground",
                "AppDependencies",
                "Analytics",
                "Encyclopedia",
                // The memories' cards and viewer, shared with the creature detail sheet.
                "MemoryUI",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
            ],
            resources: [.process("Resources")]
        ),

        .target(
            name: "Settings",
            dependencies: [
                "Models",
                "SharedUI",
                "AppDependencies",
                "Analytics",
                "Onboarding",
                "Feedback",
                "WhatsNew",
                "WidgetGuideUI",
                // The walk-reminders schedule, opened from its row: its only door since the
                // tank's Reminders pill went.
                "WalkReminders",
                // The widgets at the top of the screen are the shipped widget view, drawn in
                // the app with the reader's own tank (`TankWidgetShowcase`).
                "Widgets",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
            ],
            resources: [.process("Resources")]
        ),

        // The changelog screen pushed from Settings. Its own target rather than
        // part of `Settings` because its content grows by a handful of strings
        // every release and would otherwise swamp that feature's chrome
        // catalog, and because a future auto-present after an update wants the
        // catalog without going through Settings. No reducer - it is a
        // read-only pushed leaf, like `LegalDocumentView`.
        .target(
            name: "WhatsNew",
            dependencies: [
                "SharedUI",
            ],
            resources: [.process("Resources")]
        ),

        .target(
            name: "Feedback",
            dependencies: [
                "Models",
                "SharedUI",
                "AppDependencies",
                "Analytics",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
            ],
            resources: [.process("Resources")]
        ),

        // A memory for the running tank's current stage: the camera, a one-line caption and
        // the save. A leaf: the tank presents it and hears back through its delegate.
        .target(
            name: "TankMemory",
            dependencies: [
                "Models",
                "SharedUI",
                "AppDependencies",
                "Analytics",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
            ],
            resources: [.process("Resources")]
        ),

        // The tank memories' views, store-less: the stage cards, the Memories section and the
        // full-screen viewer's page. The creature detail sheet and the Gallery both draw them,
        // and those two are mid-tier features that may not depend on each other, so the views
        // live in a leaf both import. Not in `SharedUI`: its catalog and these views would be
        // copied into the widget and watch products, which never show a memory. Each feature
        // reads the photos itself through `MemoryPhotoRepository`; this target reads nothing.
        .target(
            name: "MemoryUI",
            dependencies: [
                "Models",
                "SharedUI",
            ],
            resources: [.process("Resources")]
        ),

        // The completed tank's share picker: a card for each memory the tank kept, then the
        // creature's portrait. A leaf the tank presents; it reads the photos itself through
        // `MemoryPhotoRepository` and draws the cards through SharedUI's `ShareCardView`.
        .target(
            name: "CompletionShare",
            dependencies: [
                "Models",
                "SharedUI",
                "AppDependencies",
                "Analytics",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
            ],
            resources: [.process("Resources")]
        ),

        .target(
            name: "WalkReminders",
            dependencies: [
                "Models",
                "SharedUI",
                "AppDependencies",
                "Analytics",
                // Today's walk projection - the line under the tank's bar - which a reminder
                // queued for today states. A rules leaf, so no cycle.
                "Progression",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
            ],
            resources: [.process("Resources")]
        ),

        // The Progress tab. Its root view is `ProgressTabView`: a `ProgressView`
        // declared in here would shadow SwiftUI's spinner, which the cards use.
        .target(
            name: "Progress",
            dependencies: [
                "Models",
                "SharedUI",
                "AppDependencies",
                "Analytics",
                // The plan's arithmetic (`DailyWalkGoal`, `StepPace`,
                // `WalkPlanProjection`), which the tab's plan cards read.
                "Progression",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
            ],
            resources: [.process("Resources")]
        ),

        .target(
            name: "HealthSync",
            dependencies: [
                "Models",
                "AppDependencies",
                "Analytics",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
            ]
        ),

        .target(
            name: "Progression",
            dependencies: [
                "Models",
                "AppDependencies",
                "Analytics",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
            ]
        ),

        .target(
            name: "CreatureSimulation",
            dependencies: [
                "Models",
                "SharedUI",
                "Analytics",
                "CreatureDetail",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
            ],
            resources: [.process("Resources")]
        ),

        // Reusable water background — a themed gradient + the same SpriteKit
        // ambient particle field the live tank renders + a store-less
        // celebration aura overlay. Purely additive: no existing target depends
        // on it yet. Ships its own faithful copy of the emitter tuning + driver
        // math (to be de-duplicated with CreatureSimulation in a later step).
        .target(
            name: "TankBackground",
            dependencies: [
                "Models",
                "SharedUI",
                "AppDependencies",
            ]
        ),

        // The diving buddy's art. The diver is drawn by the tank, the onboarding
        // tour and the paywall, so it lives in a leaf all three can import rather
        // than in any one of them. It stays out of `SharedUI` on purpose: a
        // resource bundle is copied into every product that links its target, and
        // the widget and watch, which link `SharedUI` but never show the diver,
        // would carry its sprites for nothing. No `CreatureArt` either. Its
        // Metal shader (the suit's recolouring) is compiled into the same
        // resource bundle, where `ShaderLibrary.bundle(.module)` finds it.
        .target(
            name: "Diver",
            dependencies: [
                "Models",
                "SharedUI",
                // Pixfin's voice: the switch the line reads and the speech service it calls.
                "AppDependencies",
                .product(name: "Sharing", package: "swift-sharing"),
            ],
            resources: [.process("Resources")]
        ),

        .target(
            name: "CreatureDetail",
            dependencies: [
                "Models",
                "SharedUI",
                "AppDependencies",
                "Encyclopedia",
                // The colour-morph sheet opens from the detail sheet's colour row, nested
                // over it, so the apply is written from here.
                "Morph",
                "Analytics",
                // The tank's memories: the section under the stats and the full-screen viewer.
                "MemoryUI",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
            ],
            resources: [.process("Resources")]
        ),

        .target(
            name: "Tank",
            dependencies: [
                "Models",
                "SharedUI",
                "AppDependencies",
                "AudioServices",
                "Analytics",
                "Progression",
                "ThemePicker",
                "WalkReminders",
                "Paywall",
                // The morph sheet is presented on Tank rather than on the naming
                // step, so a purchase effect outlives the navigation-stack
                // element that opened it.
                "Morph",
                "CreatureSimulation",
                "TankBackground",
                "WidgetGuideUI",
                // The diving buddy visits the tank at its milestones: a hello, a goal met,
                // a stage-up and the completed tank. A leaf that presents nothing.
                "Diver",
                // A memory for the creature's current stage, from the camera button on the
                // water. A leaf the tank presents.
                "TankMemory",
                // The completed tank's Share, when the tank kept memories: a picker of their
                // cards and the portrait's. A leaf the tank presents.
                "CompletionShare",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
            ],
            resources: [.process("Resources")]
        ),

        .target(
            name: "AppRoot",
            dependencies: [
                "Models",
                "SharedUI",
                "AppDependencies",
                "Analytics",
                // Explicit rather than transitive through `Tank`: WatchSync
                // derives the creature's current growth stage to decide which
                // sprite the watch needs.
                "Progression",
                "Gallery",
                "Settings",
                // Named directly rather than leaned on through Settings: the app screen
                // decides the auto-presented changelog sheet and renders it.
                "WhatsNew",
                "Tank",
                "Progress",
                "HealthSync",
                "Paywall",
                // The launch screen: Pixfin rising out of the water while the first load runs.
                "Diver",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
            ],
            resources: [.process("Resources")]
        ),

        .target(
            name: "Root",
            dependencies: [
                // `Root` does not render a sprite; it is here to make the *app*
                // the product that ships the ~93 MB catalog. Xcode copies an SPM
                // resource bundle into every product linking its target, so this
                // dependency is a shipping manifest, not a code dependency -
                // `SharedUI.Species.uiImage` finds the bundle at runtime and
                // needs no link. Deliberately absent from `Widgets`, `WatchUI`
                // and `WatchComplications`: those render their one sprite from
                // `CreatureSpriteCache` instead, which is what keeps the watch
                // under the 75 MB ceiling and the widget extension from carrying
                // a second copy inside the app.
                .product(name: "CreatureArt", package: "CreatureArt"),
                "Onboarding",
                "AppRoot",
                "Paywall",
                "Progression",
                "WalkReminders",
                // Named directly, not leaned on transitively through Settings:
                // launch records the current changelog version, so it reads
                // `Changelog.latestVersion`.
                "WhatsNew",
                "Models",
                "SharedUI",
                "AppDependencies",
                "GlanceShowcase",
                "Analytics",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
            ]
        ),

        // MARK: Watch

        // watchOS feature layer — the watch's reducers + SwiftUI views.
        // Consumed only by the thin `Watch/` Xcode target (which mounts
        // `WatchAppView`), mirroring how the iOS app mounts `Root`.
        //
        // It does **not** reuse the phone's WalkReminders or HealthSync reducers,
        // though it listed both for a long time without importing either. The
        // watch is a glance: every value it renders arrives in the synced
        // snapshot, so beyond the shared layers all it needs is the pure
        // progression rules it derives the bar and the stage from.
        .target(
            name: "WatchUI",
            dependencies: [
                "Models",
                "SharedUI",
                "AppDependencies",
                "Analytics",
                "Progression",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
            ],
            resources: [.process("Resources")]
        ),

        // watchOS complication (WidgetKit). Lean target — timeline provider +
        // views + the `Widget` — mounted by the thin watch widget-extension's
        // @main WidgetBundle. Reads the synced snapshot via WatchSnapshotStore.
        .target(
            name: "WatchComplications",
            dependencies: [
                "Models",
                "SharedUI",
                "AppDependencies",
                "Progression",
            ],
            resources: [.process("Resources")]
        ),

        // iOS home-screen widget (WidgetKit). Lean target — timeline provider +
        // views + the `Widget` — mounted by the thin `Widget/` Xcode target's
        // @main WidgetBundle. Renders the fully-computed `WatchTankSnapshot`
        // the app caches to the App Group via `WidgetSnapshotStore` — the same
        // projection the watch receives, so the two can't drift — rather than
        // re-reading the `@Shared` slices itself. Its creature sprite comes
        // from `CreatureSpriteCache` in that same container, because this
        // target deliberately does not link `CreatureArt`.
        .target(
            name: "Widgets",
            dependencies: [
                "Models",
                "SharedUI",
                "AppDependencies",
                "Progression",
            ],
            resources: [.process("Resources")]
        ),

        // The widget how-to Settings and the tank present: its sheet, and the pictures of the
        // system's own screens its steps show, an iPhone drawn in code around each. Its own
        // target, out of `SharedUI` where it began, because the pictures draw the real widget
        // with the reader's creature in it and `Widgets` depends on `SharedUI`. What the guide
        // explains, `WidgetGuide`, stays in `SharedUI`, where the tank and the UI tests read it,
        // and so does the drawn iPhone itself (`PhoneMockup`, with its status bar), which
        // onboarding's first page turns through Pixfin's own screens.
        // App-only: nothing the widget or the watch links depends on it.
        .target(
            name: "WidgetGuideUI",
            dependencies: [
                "Models",
                "SharedUI",
                "Widgets",
            ],
            resources: [.process("Resources")]
        ),

        // MARK: Marketing

        // The DEBUG screens the App Store screenshots are captured from that
        // aren't app screens: 06_Glance's home-screen widget and watch glance on
        // black, the water behind each screenshot, and the watch deck's page. Its
        // own target rather than a corner of `Root` for two reasons: it is the
        // only thing in the app that links BOTH `Widgets` and `WatchUI` (two
        // surfaces that otherwise belong to other processes entirely), and it
        // carries the watch bezel artwork, which has no business sitting in the
        // app's routing spine. The screens are reached only from a DEBUG branch
        // in `RootView`; the watch, `WatchGlanceMockup`, is also onboarding's,
        // which draws the same watch under its home-screen page's copy.
        .target(
            name: "GlanceShowcase",
            dependencies: [
                "Models",
                "SharedUI",
                "AppDependencies",
                "TankBackground",
                "Widgets",
                "WatchUI",
            ],
            resources: [.process("Resources")]
        ),

        // MARK: Tests

        .testTarget(name: "ModelsTests",       dependencies: ["Models"]),
        .testTarget(name: "AudioServicesTests", dependencies: ["AudioServices"]),
        .testTarget(
            name: "SharedUITests",
            dependencies: [
                "SharedUI",
                "Models",
                // The bundled species, journey and morph catalogs, which these
                // tests iterate rather than re-declaring entries inline.
                "AppDependencies",
                "AppTesting",
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ]
        ),
        // `CreatureArt` because `CreatureSpriteResolutionTests` asserts every
        // shipped species resolves; this target does not link `AppTesting`,
        // which is where the other test bundles get the catalog from.
        .testTarget(
            name: "AppDependenciesTests",
            dependencies: [
                "AppDependencies",
                "SharedUI",
                "Models",
                .product(name: "CreatureArt", package: "CreatureArt"),
            ]
        ),
        .testTarget(
            name: "AnalyticsTests",
            dependencies: [
                "Analytics",
                "AppTesting",
                // Direct, so the background delivery gate can be driven with a
                // stub `ApplicationStateService` rather than left to whatever the
                // test host's real application state happens to be.
                "AppDependencies",
                // Direct, so the provider's config posture can be asserted
                // against a real PostHogConfig rather than a stand-in.
                .product(name: "PostHog", package: "posthog-ios"),
            ]
        ),
        .testTarget(
            name: "AppRootTests",
            // `Tank`, `ThemePicker`, `Settings` and `Gallery` are test-only: the
            // Gallery-to-Tank raise-next case asserts that the *species* crossed
            // the tab boundary, which is visible as the seeded theme step and
            // `pendingPreferredSpecies`; the HealthKit-access case asserts both
            // the tank prompt flag and the Settings status row; and the
            // tank-completion case asserts the archived creature reached the
            // Gallery's roster - all internal to those targets. Without them the
            // tests would pass even if AppFeature dropped what it forwards.
            dependencies: [
                "AppRoot", "Models", "AppDependencies", "AppTesting", "Analytics",
                "Tank", "ThemePicker", "Settings", "WhatsNew", "Morph", "Gallery",
                // The hard-gate cases assert the paywall the gate seats.
                "Paywall",
                // The tab cases assert the Progress tab's own state: its connect prompt's
                // count, and the reads a return starts.
                "Progress",
                // The access-answer case asserts the line the tank's diving buddy says.
                "Diver",
            ]
        ),
        .testTarget(
            name: "OnboardingTests",
            dependencies: [
                "Onboarding",
                // The building page's buddy is checked against the diver's wide-page rule.
                "Diver",
                "AudioServices",
                // The reducer's creature-touch action carries the showcase's gesture.
                "CreatureSimulation",
                // The home-screen page's watch is sized against the mock-up's glance.
                "GlanceShowcase",
                // The meet page's hold and page one's sample tank are checked against
                // the tank's own budgets and stages.
                "Progression",
                // The companion page's choice is the carousel's creature and water.
                "CreatureCarousel",
                // The reminders page queues the reminder with the reminders sheet's copy.
                "WalkReminders",
                // The placement page's tile draws the showcases' own walk.
                "Widgets",
                "Models",
                "SharedUI",
                "AppDependencies",
                "AppTesting",
                "Analytics",
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(
            name: "PaywallTests",
            dependencies: [
                "Paywall",
                // A choice hands back the carousel's water for its creature.
                "CreatureCarousel",
                "Models",
                "SharedUI",
                "AppDependencies",
                "AppTesting",
                // The scene's sounds, recorded through the sound-effect service, and
                // the reactions that name them.
                "AudioServices",
                "CreatureSimulation",
                // The lines Pixfin says above the prices.
                "Diver",
                .product(name: "Sharing",         package: "swift-sharing"),
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(
            name: "CreatureCarouselTests",
            dependencies: [
                "CreatureCarousel",
                "Models",
                "SharedUI",
                "AppDependencies",
                // Carries the art into the test bundle, which the adult-sprite test
                // resolves every creature against.
                "AppTesting",
            ]
        ),
        .testTarget(
            name: "MorphTests",
            dependencies: [
                "Morph",
                "Models",
                "SharedUI",
                "AppDependencies",
                "AppTesting",
                "Analytics",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
                .product(name: "SnapshotTesting",        package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(
            name: "EncyclopediaTests",
            dependencies: [
                "Encyclopedia",
                "Models",
                // `SpeciesPhotoSizingTests` checks the photograph against
                // `CreatureArtSizing`, the shared no-upscale arithmetic.
                "SharedUI",
                "AppDependencies",
                "AppTesting",
                "Analytics",
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(
            name: "ThemePickerTests",
            dependencies: [
                "ThemePicker",
                "Models",
                "AppDependencies",
                "AppTesting",
                "Analytics",
                .product(name: "Sharing",         package: "swift-sharing"),
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(
            name: "GalleryTests",
            dependencies: [
                "Gallery",
                "Models",
                "SharedUI",
                "AppDependencies",
                "AppTesting",
                "MemoryUI",
                "Analytics",
                .product(name: "Sharing",         package: "swift-sharing"),
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(
            name: "WhatsNewTests",
            dependencies: [
                "WhatsNew",
                "AppTesting",
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(
            name: "SettingsTests",
            dependencies: [
                "Settings",
                "WhatsNew",
                "WalkReminders",
                "Models",
                "SharedUI",
                "AppDependencies",
                "AppTesting",
                "Analytics",
                .product(name: "Sharing",         package: "swift-sharing"),
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(
            name: "FeedbackTests",
            dependencies: [
                "Feedback",
                "Models",
                "SharedUI",
                "AppDependencies",
                "AppTesting",
                "Analytics",
                .product(name: "Sharing",         package: "swift-sharing"),
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(
            name: "WalkRemindersTests",
            dependencies: [
                "WalkReminders",
                "Models",
                "Progression",
                "SharedUI",
                "AppDependencies",
                "AppTesting",
                .product(name: "Sharing",         package: "swift-sharing"),
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(
            name: "ProgressTests",
            dependencies: [
                "Progress",
                "Models",
                "SharedUI",
                "AppDependencies",
                "AppTesting",
                "Analytics",
                // `DailyWalk`, which the tab's plan history is checked against: the tank and
                // the tab must never show two goals for one day.
                "Progression",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
                .product(name: "SnapshotTesting",        package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(
            name: "RootTests",
            dependencies: [
                "Root",
                "Onboarding",
                "Tank",
                "SharedUI",
                "AppRoot",
                "AppDependencies",
                "AppTesting",
                "Models",
                "Paywall",
                "Analytics",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
                .product(name: "SnapshotTesting",        package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(
            name: "HealthSyncTests",
            dependencies: [
                "HealthSync",
                "Models",
                "AppDependencies",
                "AppTesting",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
            ]
        ),
        .testTarget(
            name: "ProgressionTests",
            dependencies: [
                "Progression",
                "Models",
                "AppDependencies",
                "AppTesting",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
            ]
        ),
        .testTarget(
            name: "CreatureSimulationTests",
            dependencies: [
                "CreatureSimulation",
                "Models",
                "AppDependencies",
                "Analytics",
                "AppTesting",
                "CreatureDetail",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
            ]
        ),
        .testTarget(
            name: "TankBackgroundTests",
            dependencies: [
                "TankBackground",
                "Models",
                "SharedUI",
                "AppDependencies",
                "AppTesting",
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(
            name: "DiverTests",
            dependencies: [
                "Diver",
                "Models",
                // The shared word reveal, which the line suite counts heroes with.
                "SharedUI",
                // The snapshot axes and switches.
                "AppTesting",
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(
            name: "CreatureDetailTests",
            dependencies: [
                "CreatureDetail",
                "Morph",
                "Analytics",
                "Models",
                "SharedUI",
                "AppDependencies",
                "AppTesting",
                "MemoryUI",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
                .product(name: "SnapshotTesting",        package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(
            name: "TankTests",
            dependencies: [
                "Tank",
                "TankBackground",
                "Models",
                "SharedUI",
                "AppDependencies",
                "AudioServices",
                "AppTesting",
                "Analytics",
                "Progression",
                "ThemePicker",
                "WalkReminders",
                "Paywall",
                "Morph",
                "CreatureSimulation",
                "CreatureDetail",
                "Diver",
                "TankMemory",
                "CompletionShare",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
                .product(name: "SnapshotTesting",        package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(
            name: "CompletionShareTests",
            dependencies: [
                "CompletionShare",
                "Models",
                "SharedUI",
                "AppDependencies",
                "AppTesting",
                "Analytics",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
                .product(name: "SnapshotTesting",        package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(
            name: "TankMemoryTests",
            dependencies: [
                "TankMemory",
                "Models",
                "SharedUI",
                "AppDependencies",
                "AppTesting",
                "Analytics",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
                .product(name: "SnapshotTesting",        package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(
            name: "WatchUITests",
            dependencies: [
                "WatchUI",
                "Models",
                "AppDependencies",
                "AppTesting",
                "Analytics",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
                .product(name: "SnapshotTesting",        package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(
            name: "WatchComplicationsTests",
            dependencies: [
                "WatchComplications",
                "Models",
                "AppDependencies",
                "AppTesting",
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(
            name: "WidgetsTests",
            dependencies: [
                "Widgets",
                "Models",
                "AppDependencies",
                "AppTesting",
                "SharedUI",
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ]
        ),
        // The widget how-to's steps on each device: which pictures they draw, their words in
        // every language, and where each picture's finger lands.
        .testTarget(
            name: "WidgetGuideUITests",
            dependencies: [
                "WidgetGuideUI",
                "SharedUI",
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)
