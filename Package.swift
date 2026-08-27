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
        .library(name: "Encyclopedia",        targets: ["Encyclopedia"]),
        .library(name: "ThemePicker",         targets: ["ThemePicker"]),
        .library(name: "Gallery",             targets: ["Gallery"]),
        .library(name: "Settings",            targets: ["Settings"]),
        .library(name: "Feedback",            targets: ["Feedback"]),
        .library(name: "WaterLog",            targets: ["WaterLog"]),
        .library(name: "Stats",               targets: ["Stats"]),
        .library(name: "HealthSync",          targets: ["HealthSync"]),
        .library(name: "Progression",         targets: ["Progression"]),
        .library(name: "CreatureSimulation",  targets: ["CreatureSimulation"]),
        .library(name: "TankBackground",      targets: ["TankBackground"]),
        .library(name: "CreatureDetail",      targets: ["CreatureDetail"]),
        .library(name: "Tank",                targets: ["Tank"]),
        .library(name: "AppRoot",             targets: ["AppRoot"]),
        .library(name: "Root",                targets: ["Root"]),
        .library(name: "WatchUI",             targets: ["WatchUI"]),
        .library(name: "WatchComplications",  targets: ["WatchComplications"]),
        .library(name: "Widgets",             targets: ["Widgets"]),
        .library(name: "GlanceShowcase",      targets: ["GlanceShowcase"]),
    ],
    dependencies: [
        .package(url: "https://github.com/pointfreeco/swift-composable-architecture", from: "1.26.1"),
        .package(url: "https://github.com/pointfreeco/swift-sharing",                 from: "2.9.1"),
        .package(url: "https://github.com/pointfreeco/swift-dependencies",            from: "1.14.1"),
        .package(url: "https://github.com/pointfreeco/swift-snapshot-testing",        from: "1.19.4"),
        .package(url: "https://github.com/PostHog/posthog-ios",                       from: "3.69.3"),
        .package(url: "https://github.com/getsentry/sentry-cocoa",                    from: "9.24.0"),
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
        // Leaf — only `Tank` consumes the services; depends on swift-dependencies
        // alone, resolves its audio via `Bundle.module`.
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
                "Analytics",
                "TankBackground",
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
                "Paywall",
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
                "Paywall",
                "Feedback",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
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

        .target(
            name: "WaterLog",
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
            name: "Stats",
            dependencies: [
                "Models",
                "SharedUI",
                "AppDependencies",
                "Analytics",
                "Paywall",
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

        .target(
            name: "CreatureDetail",
            dependencies: [
                "Models",
                "SharedUI",
                "AppDependencies",
                "Encyclopedia",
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
                "WaterLog",
                "Stats",
                "Paywall",
                "CreatureSimulation",
                "TankBackground",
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
                "Gallery",
                "Settings",
                "Tank",
                "HealthSync",
                "Paywall",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
            ],
            resources: [.process("Resources")]
        ),

        .target(
            name: "Root",
            dependencies: [
                "Onboarding",
                "AppRoot",
                "WaterLog",
                "Models",
                "SharedUI",
                "AppDependencies",
                "GlanceShowcase",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
            ]
        ),

        // MARK: Watch

        // watchOS feature layer — the watch's reducers + SwiftUI views.
        // Consumed only by the thin `Watch/` Xcode target (which mounts
        // `WatchAppView`), mirroring how the iOS app mounts `Root`.
        //
        // It does **not** reuse the phone's WaterLog or HealthSync reducers,
        // though it listed both for a long time without importing either. The
        // watch owns its own logging page, and every value it renders arrives
        // in the synced snapshot, so beyond the shared layers all it needs is
        // the pure progression rules it derives bars and stages from.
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
        // @main WidgetBundle. Reads the App Group `@Shared` slices directly
        // (the phone process can, unlike the watch) and folds them into the
        // same `WatchTankSnapshot` view-model the watch complication uses.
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

        // MARK: Marketing

        // The App Store deck's 07_WidgetAndWatch frame — the home-screen widget
        // and the watch glance composited over the empty tank's water. Its own
        // target rather than a corner of `Root` for two reasons: it is the only
        // thing in the app that links BOTH `Widgets` and `WatchUI` (two surfaces
        // that otherwise belong to other processes entirely), and it carries the
        // watch bezel artwork, which has no business sitting in the app's
        // routing spine. Reached only from a DEBUG branch in `RootView`.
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
        .testTarget(
            name: "SharedUITests",
            dependencies: [
                "SharedUI",
                "Models",
                // The marketing card export renders any species the bundled
                // catalog knows, rather than re-declaring species inline.
                "AppDependencies",
                "AppTesting",
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(name: "AppDependenciesTests", dependencies: ["AppDependencies", "SharedUI", "Models"]),
        .testTarget(
            name: "AnalyticsTests",
            dependencies: [
                "Analytics",
                "AppTesting",
                // Direct, so the provider's config posture can be asserted
                // against a real PostHogConfig rather than a stand-in.
                .product(name: "PostHog", package: "posthog-ios"),
            ]
        ),
        .testTarget(
            name: "AppRootTests",
            // `Tank` and `ThemePicker` are test-only: the Gallery-to-Tank
            // raise-next case asserts that the *species* crossed the tab
            // boundary, which is visible as the seeded theme step and
            // `pendingPreferredSpecies` - both internal to those targets. Without
            // them the test would pass even if AppFeature dropped the species.
            dependencies: [
                "AppRoot", "Models", "AppDependencies", "AppTesting", "Analytics",
                "Tank", "ThemePicker",
            ]
        ),
        .testTarget(
            name: "OnboardingTests",
            dependencies: [
                "Onboarding",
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
                "Models",
                "SharedUI",
                "AppDependencies",
                "AppTesting",
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(
            name: "EncyclopediaTests",
            dependencies: [
                "Encyclopedia",
                "Models",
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
                "Analytics",
                .product(name: "Sharing",         package: "swift-sharing"),
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(
            name: "SettingsTests",
            dependencies: [
                "Settings",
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
            name: "WaterLogTests",
            dependencies: [
                "WaterLog",
                "Models",
                "SharedUI",
                "AppDependencies",
                "AppTesting",
                .product(name: "Sharing",         package: "swift-sharing"),
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(
            name: "StatsTests",
            dependencies: [
                "Stats",
                "Models",
                "SharedUI",
                "AppDependencies",
                "AppTesting",
                "Analytics",
                "Paywall",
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
                "AppRoot",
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
            name: "CreatureDetailTests",
            dependencies: [
                "CreatureDetail",
                "Models",
                "SharedUI",
                "AppDependencies",
                "AppTesting",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
                .product(name: "Sharing",                package: "swift-sharing"),
                .product(name: "SnapshotTesting",        package: "swift-snapshot-testing"),
            ]
        ),
        .testTarget(
            name: "TankTests",
            dependencies: [
                "Tank",
                "Models",
                "SharedUI",
                "AppDependencies",
                "AudioServices",
                "AppTesting",
                "Analytics",
                "Progression",
                "ThemePicker",
                "WaterLog",
                "Paywall",
                "CreatureSimulation",
                "CreatureDetail",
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
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)
