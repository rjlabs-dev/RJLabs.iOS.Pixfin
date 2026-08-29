// swift-tools-version: 6.3
import PackageDescription

// The creature art catalog as a package of its own, and the separation is
// structural rather than cosmetic.
//
// It began as a target inside the root Pixfin package, carved out of `SharedUI`
// because an SPM resource bundle is copied into *every product that links its
// target* - so 115 MB of sprites sitting in the one target everything depends
// on shipped four times in a single archive (app, widget extension, watch app,
// watch complication) and pushed `PixfinWatch.app` to 213 MB against App Store
// Connect's 75 MB ceiling.
//
// Splitting it out fixed the watch, which simply does not link it. **It does not
// fix iOS**, where the app and its widget extension still carry one copy each,
// and the reason is worth writing down because the remedy looks obvious and is
// wrong twice over.
//
// The idea was a `type: .dynamic` product so both share one embedded framework.
// From inside the root package that does not even build: `SharedUI` depended on
// this as a sibling *target*, target dependencies within a package are always
// linked statically, and SwiftPM refuses to link one target both ways in the
// same build ("linked as a static library by 'Pixfin' and 'CreatureArt', but
// cannot be built dynamically because there is a package product with the same
// name"). Crossing a package boundary removes that constraint, so this package
// exists and the dynamic build succeeded - and it still achieved nothing,
// because **Xcode copies an SPM resource bundle into every product that links
// the target, whether the linkage is static or dynamic**. Measured: the shared
// `CreatureArt.framework` came to 380 KB while `CreatureArt_CreatureArt.bundle`
// was duplicated at 93 MB into both `Pixfin.app` and `PixfinWidget.appex`,
// exactly as before. Only code is shared by a framework; resources are not.
//
// It also broke every test bundle. `Bundle.module` looks in
// `Bundle.main.resourceURL` then `Bundle(for: BundleFinder.self).resourceURL`,
// and with the code in a framework the second path resolves to
// `CreatureArt.framework/`, which holds no resources. That works in the app
// only because `Bundle.main` is `Pixfin.app/`, which happens to carry the
// bundle; an `.xctest` matches neither path and traps with "unable to find
// bundle named CreatureArt_CreatureArt".
//
// So the product is **static**, and the second iOS copy was removed the only way
// it can be: by having fewer products link this target. Nothing reaches it
// transitively any more - `SharedUI` used to, and since `SharedUI` is linked by
// everything that put the catalog everywhere. `SharedUI.Species.uiImage` now
// locates this bundle by name at runtime and needs no link at all, so linking
// here is purely a statement about *which product ships the art*:
//
//   Root         - the iOS app, the one shipping product that carries it
//   AppTesting   - test bundles, so snapshot suites render real creatures
//
// Widgets, WatchUI and WatchComplications deliberately link none of it and
// render their single sprite from `CreatureSpriteCache` instead.
let package = Package(
    name: "CreatureArt",
    defaultLocalization: "en",
    // watchOS is declared even though nothing on the watch links this, so the
    // manifest stays loadable from a root package that supports both. The
    // exclusion is no longer a platform condition but a plain absence: no
    // watchOS target lists this product. If art ever reappears in a watch
    // bundle, look for a new dependency edge rather than a broken condition.
    platforms: [
        .iOS(.v26),
        .watchOS(.v26)
    ],
    products: [
        // Static. `type: .dynamic` was tried here and reverted: it shares only
        // the 380 KB binary while Xcode still copies the 93 MB resource bundle
        // into every linking product, and it breaks `Bundle.module` in every
        // test bundle. See the note above before reaching for it again.
        .library(name: "CreatureArt", targets: ["CreatureArt"]),
    ],
    targets: [
        // Resources and one bundle accessor. Deliberately dependency-free: a
        // target with no dependencies cannot be dragged into a product through
        // a transitive edge nobody noticed.
        .target(
            name: "CreatureArt",
            resources: [.process("Resources")]
        ),
    ]
)
