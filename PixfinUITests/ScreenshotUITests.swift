import Models
import SharedUI
import XCTest

/// App Store screenshot capture via fastlane `snapshot` — companion-first order: lead with the
/// creature, demote stats to depth. A launch-day app can't out-authority a stats-led rival
/// (awards / press / embedded-review wall it doesn't have yet), so it wins frame 1 on the
/// maturing creature such a rival structurally can't show.
///
/// Each test seats a polished, deterministic state with a `screenshot*` launch flag (seeded
/// app-side in `AppLaunch.seedScreenshotStateIfRequested`), navigates to the target screen, and
/// calls `snapshot(_:)`. One independent test per XCUITest-reachable App Store screen. Run with
/// `fastlane screenshots`, which drives these once per device per language — iPhone 18 Pro Max
/// (6.9") + iPad Pro 13-inch (M5) (13"), across all nine shipped localizations per
/// `fastlane/Snapfile`; `snapshot(_:)` is a harmless no-op outside fastlane. The tests are
/// device- and locale-agnostic: they navigate by accessibility id and snapshot, so the same eight
/// functions produce every device × language set with no branching. The lane files the flat,
/// device-prefixed output it leaves behind into `<language>/{iPhone,iPad,watch}/`.
///
/// **Locale-agnostic means id-only, and it is a live constraint rather than a nicety.** snapshot
/// relaunches the app under `-AppleLanguages` / `-AppleLocale` for each language, so any selector
/// that matches on visible English text stops resolving in the other eight. Everything here goes
/// through `AccessibilityID`; the one place that could still fall back to a title is the Gallery
/// tab, which is why that call passes an explicit `fallbackIndex`.
///
/// Frame order (companion-first), with the creature each frame stars:
///   01_Hero      — clownfish · Tropical Reef, in a hero pose (frozen centered via `screenshotPose`)
///   02_Meet      - betta · Freshwater / Quiet Pond, at the "meet your fish" naming step, with
///                  the colour-morph offer sitting under the name field
///   03_Completed - jellyfish · Deep Sea / Deep Sea Descent, the "Tank complete!" scene (frozen
///                  via `screenshotPose`)
///   04_FloodedForest - angelfish · Amazon / Flooded Forest, premium creature variety (frozen via
///                  `screenshotPose`)
///   05_Gallery   — the full 32-species roster grid + lifetime-stats header
///   06_Progress  - goldfish · Freshwater behind the Progress tab: the reader's plan, six weeks in
///                  and half the way to 8,000 a day (depth, demoted from the lead)
///   07_WidgetAndWatch — guppy · Freshwater, on a home-screen widget above an Apple Watch, over
///                  the Still Water scene (the "widget + watch, both free" wedge)
///
/// Plus the **watch deck** - its own App Store screenshot slot at its own pixel size, so its one
/// frame is cropped out of the phone capture rather than filed beside it:
///   08_WatchGlance - guppy · Freshwater, the wrist's tank glance
///
/// **How the four creature frames were picked.** Every species in the catalog now ships art, so
/// the old constraint — use whichever creatures had sprites — is gone and the choice is purely
/// what sells. Three rules did the work:
///
///   1. *Frame 1 is a fish, and the most recognisable one there is.* Its listing headline is "A
///      fish that grows when you do", so it cannot be an invertebrate, and at thumbnail size
///      recognition beats novelty. The clownfish also fixed a second problem: the freshwater
///      palette renders as a pale wash in Light mode, so the lead frame used to be the palest tile
///      in the deck. The reef's dedicated turquoise is the most saturated water in the app.
///   2. *No two frames share a biome, and one of them is dark.* The deck reads turquoise → pale
///      pond → deep navy → igapó green, which is what stops four tank screenshots looking like one
///      screenshot recoloured. Frame 3 is the only dark tile, and it is also the deck's one
///      non-fish: the completion scene is where the creature's own name and its archived stats are
///      rendered, so a medusa there says *creature* where a fish would only say another fish.
///   3. *The free tier keeps a frame, and it is 02_Meet.* Freshwater, Quiet Pond and the betta are
///      all free, so the one frame a non-subscriber can reproduce exactly is the naming step. It
///      used to be 03_Completed, until that frame left Freshwater to put a premium creature on the
///      celebration; the free tier moved rather than being dropped.
///
/// **02_Meet's betta has to be a species that carries morphs, and that is what fixes the rest of
/// the deck.** The colour-morph offer that frame exists to show is limited to three species in v1 -
/// goldfish, betta, guppy, all of them Freshwater - so the naming step either stars one of those
/// three or has nothing under its name field. That single constraint satisfies rule 3 on its own,
/// which is what freed 03_Completed to leave Freshwater entirely and gave rule 2 its fourth
/// distinct biome. The deck came out *more* varied for having one frame pinned, not less.
///
/// **Satoyama is the one theme absent from the tank frames** - four frames cannot cover five. It
/// carried 02_Meet until the morph row moved that frame onto Freshwater, and it is well
/// represented in 05_Gallery alongside Amazon's poison frog and piranha.
///
/// Neither glance surface is reachable by XCUITest in its own right — the widget is a separate
/// extension process, the watch a separate watchOS target with no XCUITest/snapshot capture path.
/// The last two frames get around that by rendering the real views INSIDE the app:
/// 07_WidgetAndWatch composites the real `TankWidgetView` and the real `TankGlancePage` over the
/// Still Water scene, and the watch deck mounts the real watch page inside a real watch point
/// canvas. That makes both ordinary members of this suite - captured on every device ×
/// language pass, never re-added by hand.
///
/// **The watch deck is cropped, not captured at size.** A watch screenshot has to be exactly
/// 422 × 514 px (Apple Watch Ultra 3, 49 mm) and a phone can't produce that directly, so
/// 08 captures the whole device screen with the watch canvas centred on black and the
/// `screenshots` lane cuts it down. Geometry lives on `WatchShowcaseView`, mirrored in the Fastfile.
///
/// The two hand-captured frames all this supersedes are kept below, because each still captures
/// something these can't - a real placed widget on a real home screen, and a real watch sim.
/// Both are optional now. `clear_previous_screenshots` wipes `fastlane/screenshots/` on every run,
/// so re-add them after a run if you want them:
///   07_Watch     — run the PixfinWatch app on the Apple Watch Series 11 (46mm) / watchOS 26 sim
///                  with `-uitest-screenshot-watch` in the scheme's Run arguments (the sim has no
///                  phone sync, so this seeds a demo tank glance — see `WatchLaunch`); capture and
///                  save as `en-US-07_Watch.png`.
///   08_Widget    — run the Pixfin app scheme with `-uitest-screenshot-widget` (seeds the "Sunny"
///                  clownfish hero tank so the widget the app writes renders it — see
///                  `AppLaunch`), add the widget to the home screen, capture, save as
///                  `en-US-08_Widget.png`.
///
/// Both manual seeds mirror 01_Hero's creature and theme on purpose — they sit beside the hero
/// frame in the listing, so they move whenever the hero's species does.
///
/// Needs `SnapshotHelper.swift` in this target (provides `setupSnapshot` / `snapshot`).
final class ScreenshotUITests: PixfinUITestCase {

    override func setUpWithError() throws {
        try super.setUpWithError()
        // fastlane snapshot: configure the shared `app` so `snapshot(_:)` saves into the capture
        // directory. MUST run before `app.launch()`.
        //
        // SnapshotHelper (v1.30+) marks `setupSnapshot`/`snapshot` `@MainActor`, but this UI-test
        // target is nonisolated by default (Swift 5, no MainActor default isolation) — like every
        // other suite here. XCUITest runs its lifecycle + test bodies on the main thread, so
        // bridge to the main actor with `MainActor.assumeIsolated` rather than annotating the
        // class/methods `@MainActor` (which would be the only isolated suite in the target and
        // would change the isolation of this `setUpWithError` override).
        MainActor.assumeIsolated {
            setupSnapshot(app)
        }
    }

    /// 01_Hero - the companion-first lead: a tank-#3+ **clownfish on the Tropical Reef**, a sub-adult
    /// one walk from maturing (a creature matures on the step that completes its tank, so this is
    /// as grown as a running tank's creature gets), the steps bar, the named pills.
    /// `screenshotPose` freezes the creature centered + upright so the frame is a deterministic,
    /// flattering hero shot rather than a random point in the perpetual swim.
    /// `premiumEntitlement` keeps the reef theme rendering through the async
    /// StoreKit reconcile — the tank is seeded rather than created, but entitlement still has to
    /// survive that pass.
    func testScreenshot01Hero() {
        launchScreenshot(.screenshotHome, .premiumEntitlement, .screenshotPose)
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 15),
                      "active tank scene never appeared")
        MainActor.assumeIsolated { snapshot("01_Hero") }
    }

    /// 02_Meet - the "meet your fish" naming moment. Walks the new-tank flow (Freshwater → Quiet
    /// Pond → betta) to the CreatureNaming step, where the species hero + name + Confirm read as
    /// meeting the creature - and where the **colour-morph offer** sits under the name field. That
    /// row is the frame's second job and the reason the walk ends on a betta.
    ///
    /// **Betta, because the morph row only exists on a species that has morphs.** They are
    /// v1-limited to goldfish / betta / guppy, so a creature outside that three - the koi this
    /// used to walk - reaches this screen with nothing under the name field at all. All three carry five varieties, so the
    /// betta wins on the art rather than the count: its patterns are whole fields of colour - a
    /// marbled body, a banded fin - which still read at the row's 44pt thumbnail where the guppy's
    /// finer markings do not, and its blue-body / red-fin canonical is the showiest hero of the
    /// three. The picker screens render the chosen journey's water behind them, and Quiet Pond is
    /// the free tier's alternate Freshwater scene - duckweed on a still pond, a calmer and more
    /// distinctive ground for a naming form than the default drift.
    ///
    /// **`premiumEntitlement` is what gets the walk this far**: starting a tank needs premium, so
    /// without it the flow stops at the theme step's gate. It used to do a second job, deciding
    /// what the morph row shows - a subscriber's carried no price and needed no StoreKit round
    /// trip, where a free-tier row waited on a mocked fetch and then printed a hardcoded `$0.99`,
    /// a US price sitting in the middle of the German, Japanese and Chinese frames. The morph is
    /// free to everyone who can open the app, so no row has a price and none of them fetches.
    ///
    /// `screenshotMeet` seeds the no-tank baseline (so the Tank tab is rooted on the flow's theme
    /// step, which is where the walk starts), names the creature "Ember" (app-side, DEBUG), AND
    /// suppresses the field auto-focus so no keyboard crowds the frame. That is 03_Completed's
    /// betta's name on purpose - see the continuity note on the suite above.
    func testScreenshot02Meet() {
        launchScreenshot(.screenshotMeet, .premiumEntitlement)
        // Walk theme (Freshwater) → journey (Quiet Pond) → species (betta) → name. There is no
        // entry CTA to tap first: with no tank the theme step *is* the tab's root, so the wait
        // below is what covers a cold launch before the first tap.
        XCTAssertTrue(element(AccessibilityID.CreateTank.themeRoot).waitForExistence(timeout: 15),
                      "theme step never appeared")
        tapButton(AccessibilityID.CreateTank.theme(.freshwater))
        tapButton(AccessibilityID.CreateTank.themeContinue)
        tapButton(AccessibilityID.CreateTank.journey("quiet-pond"))
        tapButton(AccessibilityID.CreateTank.journeyContinue)
        tapButton(AccessibilityID.CreateTank.species("betta"))
        tapButton(AccessibilityID.CreateTank.speciesContinue)
        XCTAssertTrue(app.textFields[AccessibilityID.CreateTank.nameField].waitForExistence(timeout: 15),
                      "naming step never appeared")
        // The morph row is the point of this frame, so its absence is a failure rather than a
        // quieter capture: it disappears the moment the walk lands on a species with no morph, or
        // one whose variant art stops resolving (`resolvesEveryStage` gates the offer).
        XCTAssertTrue(element(AccessibilityID.CreateTank.morphRow).waitForExistence(timeout: 15),
                      "colour-morph offer row never appeared")
        MainActor.assumeIsolated { snapshot("02_Meet") }
    }

    /// 03_Completed - the "Tank complete!" celebration scene (creature name, stats grid,
    /// Start-a-new-tank), starring a **moon jellyfish on Deep Sea Descent**. `screenshotPose`
    /// freezes the still-mounted creature centered AND suppresses the on-appearance bloom replay,
    /// so the celebration is a deterministic hero frame rather than a mid-bloom animation.
    ///
    /// **The non-fish belongs on this frame rather than on 04.** This is the one tile that renders
    /// the creature's own name beside its archived stats, so it is where the collection claim is
    /// actually made - and a medusa there says *creature* where a fish would only say another
    /// fish. It is also the deck's one dark tile: the completion aura over deep-sea-descent's navy
    /// is the best that flourish looks anywhere in the app, which is worth spending on the frame
    /// whose whole subject is the payoff. The two arguments used to belong to 04 and moved here
    /// together, because they were always arguments about a *celebration* rather than about a
    /// premium-variety shot.
    ///
    /// **`premiumEntitlement` does two jobs here.** Deep Sea is a premium theme, and
    /// the hard paywall covers the app for anybody the launch gate finds without a
    /// running tank, which a seeded *completed* tank is - and the old cadence fired
    /// the guided offer for a free user at
    /// ordinal 1 and every third ordinal after - which the seeded ordinal 15 is. Only a *detected*
    /// completion trips that and this tank is seeded already-complete, so the capture was never
    /// actually landing on a paywall over the celebration; the entitlement makes that true by
    /// construction rather than by timing.
    ///
    /// The seed names it "Bubbles" to match the dev roster's jellyfish.
    func testScreenshot03Completed() {
        launchScreenshot(.screenshotCompleted, .premiumEntitlement, .screenshotPose)
        XCTAssertTrue(element(AccessibilityID.Tank.completedRoot).waitForExistence(timeout: 15),
                      "completed-tank scene never appeared")
        MainActor.assumeIsolated { snapshot("03_Completed") }
    }

    /// 04_FloodedForest - premium creature variety: an **angelfish in the Amazon**, swimming over
    /// `flooded-forest`'s igapó green. `premiumEntitlement` keeps the entitlement through the async
    /// StoreKit reconcile so the premium tank renders; `screenshotPose` freezes the fish centered
    /// for a clean hero frame.
    ///
    /// The angelfish is the catalog's most recognisable freshwater-aquarium silhouette - tall and
    /// finned, nothing else in the roster shaped like it - so the frame carries "there is more to
    /// unlock" without the caption having to explain what the reader is looking at. Its near-white
    /// body with black bars is also the highest-contrast creature the catalog has against green
    /// water, which is what makes a pale fish work on a scene this saturated. It took this frame
    /// when the jellyfish moved to the completion scene above; before that it was a Tropical Reef
    /// octopus, until frame 1 took the reef.
    ///
    /// **Renaming note:** this capture has been `04_Reef`, then `04_DeepSea`, and is now
    /// `04_FloodedForest`. The caption key in `marketing/screenshots/src/captions.json` moves with
    /// it - its label names the biome, so a stale key there is not a cosmetic mismatch but nine
    /// locales telling the reader they are looking at the deep sea. So do the frame's `id` and
    /// `img` in the web repo's `tools/pixfin/content.json`, which names the landing pages'
    /// screenshots - missed on the last rename, which left the pages showing the retired jellyfish.
    /// The lanes now delete a retired frame's files, so a page still pointing at one stops
    /// `fastlane web_screenshots` instead. The studio deck's slide id and its "unlock the reef 🐙"
    /// label remain stale copy from the first of those renames.
    func testScreenshot04FloodedForest() {
        launchScreenshot(.screenshotFloodedForest, .premiumEntitlement, .screenshotPose)
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 15),
                      "flooded forest tank scene never appeared")
        MainActor.assumeIsolated { snapshot("04_FloodedForest") }
    }

    /// 05_Gallery — the creature roster grid + lifetime-stats header, over the **full 32-species
    /// roster**. `premiumEntitlement` unlocks it (the free tier caps at 3 and overlays a
    /// "Subscribe to keep" paywall).
    ///
    /// The grid sorts newest-matured first, so which creatures are visible is decided by the seed
    /// records' completion dates rather than by anything this test passes — `AppLaunch`'s
    /// `screenshotRoster()` re-stamps them so the striking species lead. Without it the frame
    /// opened on whichever species happened to ship last.
    func testScreenshot05Gallery() {
        launchScreenshot(.screenshotGallery, .premiumEntitlement)
        // `fallbackIndex` is mandatory here, not defensive. `openTab`'s last resort matches the
        // tab's *visible* title, and snapshot launches this app with `-AppleLanguages` for every
        // locale in the Snapfile — so an English "Gallery" would be missing in eight of the nine
        // and the frame would fail rather than capture. The index (2) is locale-independent.
        openTab(AccessibilityID.Tab.gallery, label: "Gallery", fallbackIndex: 2)
        XCTAssertTrue(element(AccessibilityID.Gallery.root).waitForExistence(timeout: 15),
                      "gallery never appeared")
        MainActor.assumeIsolated { snapshot("05_Gallery") }
    }

    /// 06_Progress - the top of the Progress tab (depth, demoted from the lead): Goals met over
    /// this week's rings, then the reader's plan and how far it has come. `screenshotProgress`
    /// seats a plan six weeks old over the curated history shaped for it, so the frame states
    /// real arithmetic rather than a mock-up: the goal went from 4,800 a day to 6,400, half the
    /// way to 8,000, and today's is met. It was `06_Stats` until the tab replaced the Stats sheet,
    /// and the lanes derive the frame list from this file, so the caption key in
    /// `marketing/screenshots/src/captions.json` and the landing pages' `id` and `img` in the web
    /// repo's `tools/pixfin/content.json` were renamed with it.
    ///
    /// Nothing on the tab is locked, so `premiumEntitlement` changes nothing the frame shows.
    func testScreenshot06Progress() {
        launchScreenshot(.screenshotProgress, .premiumEntitlement)
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 15),
                      "active tank scene never appeared")
        // `fallbackIndex` for the reason 05_Gallery gives: the tab's visible title is localized.
        openTab(AccessibilityID.Tab.progress, label: "Progress", fallbackIndex: 1)
        XCTAssertTrue(element(AccessibilityID.Progress.root).waitForExistence(timeout: 15),
                      "progress tab never appeared")
        // The frame is the plan, so a tab still waiting on its read - or showing the Connect
        // prompt for want of steps - is a failure rather than a quieter capture.
        XCTAssertTrue(element(AccessibilityID.Progress.planProgress).waitForExistence(timeout: 15),
                      "the plan never drew")
        MainActor.assumeIsolated { snapshot("06_Progress") }
    }

    /// 07_WidgetAndWatch - the two glance surfaces on one frame: a home-screen widget above an
    /// Apple Watch, both starring the same **guppy on Freshwater**, a sub-adult one walk from
    /// maturing, with today's walk three quarters of the way round its ring, over the Still Water
    /// scene. The widget takes the family the capture device actually offers - medium on the 6.9"
    /// phone, extra-large on the 13" iPad.
    ///
    /// This is the deck's answer to the benchmark rival's loudest user complaint — it paywalls the
    /// widget and the watch app, which Pixfin's subscription includes — so the frame's whole job is
    /// to put both surfaces in one image. It is also the only frame in the suite that isn't an app
    /// screen: `screenshotGlances` swaps the root for `GlanceShowcaseView`, so there is nothing to
    /// seed and nowhere to navigate. Both device surfaces are the *real* views (not replicas), which
    /// is what stops a listing image from outliving the UI it depicts.
    ///
    /// No `premiumEntitlement`: Freshwater is the free theme and neither surface gates on
    /// entitlement, so the frame renders identically on either tier — which is the point.
    func testScreenshot07WidgetAndWatch() {
        launchScreenshot(.screenshotGlances)
        XCTAssertTrue(element(AccessibilityID.GlanceShowcase.root).waitForExistence(timeout: 15),
                      "glance showcase never appeared")
        MainActor.assumeIsolated { snapshot("07_WidgetAndWatch") }
    }

    // MARK: - Watch deck

    /// 08_WatchGlance - the watch deck's only frame: the tank glance, starring the same **guppy
    /// "Pip" on Freshwater** that 07_WidgetAndWatch's watch shows, with the same open ring for
    /// today's walk, so the two watch surfaces in the listing agree.
    ///
    /// The glance is the whole watch app, which is also why the showcase draws no page dots.
    ///
    /// No `premiumEntitlement`: Freshwater is the free theme and the watch page doesn't gate on
    /// entitlement, so the frame renders identically on either tier - which is the point, since
    /// the watch app coming with the subscription, not on top of it, is the wedge this deck exists
    /// to state.
    func testScreenshot08WatchGlance() {
        launchScreenshot(value: (.screenshotWatchPage, WatchPage.glance))
        XCTAssertTrue(element(AccessibilityID.WatchShowcase.root).waitForExistence(timeout: 15),
                      "watch glance showcase never appeared")
        MainActor.assumeIsolated { snapshot("08_WatchGlance") }
    }

    /// The `-uitest-screenshot-watch-page` vocabulary, spelled once.
    ///
    /// `WatchShowcaseView.Page` lives in `GlanceShowcase`, which this black-box target
    /// deliberately doesn't link (it takes only `SharedUI` + `Models`), so its one raw value is
    /// restated here rather than imported. Keep it in step with that enum: a typo falls through
    /// to the normal app, and it is the wait on the showcase root above that turns that into a
    /// failure rather than a tank screen filed as the watch frame.
    private enum WatchPage {
        static let glance = "glance"
    }

    // MARK: - Launch

    /// Launches with the always-on `uiTestRun` clean-slate reset + `completeOnboarding` (land on
    /// the main UI) plus the given screenshot seed flags. **Appends** to `app.launchArguments`
    /// (rather than replacing, as the base `launch()` does) so the fastlane arguments that
    /// `setupSnapshot` added in `setUp` survive.
    private func launchScreenshot(
        _ flags: UITestLaunchArgument...,
        value: (key: UITestLaunchValue, value: String)? = nil
    ) {
        var args = UITestLaunchArgument.uiTestRun.launchArguments
        args += UITestLaunchArgument.completeOnboarding.launchArguments
        for flag in flags { args += flag.launchArguments }
        if let value { args += value.key.launchArguments(value.value) }
        app.launchArguments += args
        app.launch()
    }
}
