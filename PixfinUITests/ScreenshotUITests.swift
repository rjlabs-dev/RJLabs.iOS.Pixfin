import Models
import SharedUI
import XCTest

/// App Store screenshot capture via fastlane `snapshot`: the device screens the studio in
/// `marketing/studio` draws the App Store screenshots from. Run with `fastlane screenshots`,
/// which drives this suite once per device per language - iPhone 18 Pro Max (6.9"), iPad
/// Pro 13-inch (M5) (13") and the iPhone Duo, folded, across every localization in
/// `fastlane/Snapfile`, with the simulators set to Light - and files what it leaves behind into
/// `fastlane/screenshots/<language>/{iPhone,iPad,iPhoneDuo,watch}/`.
///
/// Each frame's test seats a deterministic state with a `screenshot*` launch flag (seeded
/// app-side in `AppLaunch.seedScreenshotStateIfRequested`), navigates to its screen and calls
/// `snapshot(_:)`. The tests are device- and locale-agnostic, so the same functions produce
/// every device x language set with no branching. Beside the capture, a frame's test records
/// what the studio cuts and draws from it:
///
/// - **Regions** (`recordRegions`): where the elements its zoom-out is cut from sit on the
///   screen, read by accessibility id, in points, with the screen's own size in points so the
///   studio scales by the PNG's pixels. Filed as `<frame>.json` beside the frame's PNG.
/// - **Second screens** (`capturePart`): a frame whose zoom-out is another screen captures that
///   screen in the same test, as a part of the frame rather than a frame of its own, filed as
///   `<frame>/<part>.png` with its regions beside it. In a folder, because every PNG directly
///   in a deck folder is a frame to the upload, the pruning and the studio.
/// - **Web tank variants** (`captureWebTank`): the iPhone's active tank frames captured with the
///   creature centered in the visible water. The web render uses the nested `<frame>/web.png`.
/// - **The water behind it** (`captureWater`): the frame's background, the app's own water
///   drawn alone, filed as `fastlane/water/<deck>/<frame>.png`. Once per device in a run, not
///   once per language: water has no words.
///
/// snapshot collects only its own PNGs, and empties its cache folder after every pass, so
/// these go to `pixfin/` beside that folder in the same cache, reached the way SnapshotHelper
/// reaches it (`SIMULATOR_HOST_HOME`); the lane files them once the run is done. Outside a
/// fastlane run there is no language to file them under, and nothing is written.
///
/// **Locale-agnostic means id-only, and it is a live constraint rather than a nicety.**
/// snapshot relaunches the app under `-AppleLanguages` / `-AppleLocale` for each language, so a
/// selector that matched visible English text would stop resolving in the other eight.
/// Everything here goes through `AccessibilityID`; the one place that could still fall back to
/// a title is the Gallery tab, which is why that call passes an explicit `fallbackIndex`.
///
/// The frames:
///   01_Walk      - Goldie the goldfish, a sub-adult on Day 4 of a first tank, today's walk under
///                  the bar and a clear daytime sky (how it works)
///   02_Plan      - the Progress tab over a plan six weeks old, Goals met at its top
///                  (what you get: a little more walking every week)
///   03_Collect   - the Gallery at 12 of 32 (how much there is to collect)
///   04_GrowUp    - Goldie grown up on Day 5, and the Progress tab's Your companion card,
///                  every stage dated, as a second screen
///   05_NoStreaks - the onboarding tour's page on how Pixfin works differently, the streak
///                  pair leading both of its cards
///   06_Glance    - Sunny the clownfish's tank, and the home-screen widget and an Apple Watch
///                  showing it, drawn by the app, as a second screen
///   07_Facts     - the moon jellyfish's encyclopedia entry, its photograph and a fact
///
/// Plus the **watch deck** - its own App Store screenshot slot at its own pixel size, so its
/// one frame is cropped out of the phone capture rather than filed beside it:
///   08_WatchGlance - Sunny the clownfish on the reef, the wrist's tank glance
///
/// The frames before this set - 01_Hero to 07_WidgetAndWatch - have retired with their seeds;
/// 02_Plan took up the old Progress frame's (`screenshotProgress`) and 06_Glance the glance
/// showcase (`screenshotGlances`).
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

    /// 01_Walk - how it works: **Goldie the goldfish** on Day 4 of a first tank, a sub-adult with
    /// today's walk under the steps bar and a clear daytime sky above Still Water.
    ///
    /// `screenshotPose` holds the creature still at the scene's centre, where the capture records
    /// its frame (the studio draws the goldfish swimming out past the phone over it), and
    /// `premiumEntitlement` keeps the hard paywall down through the StoreKit reconcile.
    ///
    /// The regions are the steps panel's pieces - the bar and today's walk under it - the day
    /// line, the creature's name, and the creature itself.
    func testScreenshot01Walk() {
        app.launchArguments += UITestLaunchValue.weatherCondition.launchArguments("clear")
        app.launchArguments += UITestLaunchValue.weatherTime.launchArguments("day")
        launchScreenshot(.screenshotWalk, .premiumEntitlement, .screenshotPose)
        // Today's walk is the frame's second half, so a tank still waiting on its read is a
        // failure rather than a quieter capture; and the posed creature's element is what the
        // regions read its frame from. Either one also means the tank is up.
        XCTAssertTrue(element(AccessibilityID.Tank.dailyWalk).waitForExistence(timeout: 15),
                      "today's walk never drew under Goldie's bar")
        XCTAssertTrue(element(AccessibilityID.Tank.creature).waitForExistence(timeout: 15),
                      "the posed creature never reported where it is")
        let weather = element(AccessibilityID.Tank.weatherReadout)
        XCTAssertTrue(weather.waitForExistence(timeout: 15),
                      "the sunny weather sky never appeared")
        XCTAssertTrue(weather.isHittable, "the sunny weather readout is not visible on screen")
        MainActor.assumeIsolated { snapshot("01_Walk") }
        recordRegions(of: "01_Walk", [
            "creature": AccessibilityID.Tank.creature,
            "name": AccessibilityID.Tank.creatureName,
            "dayLine": AccessibilityID.Tank.root,
            "stepsBar": AccessibilityID.Tank.stepsBar,
            "dailyWalk": AccessibilityID.Tank.dailyWalk,
            "weather": AccessibilityID.Tank.weatherReadout,
        ])

        captureWebTank("01_Walk", waitingFor: AccessibilityID.Tank.weatherReadout)
        captureWater(.walk)
    }

    /// 02_Plan - a little more every week: the Progress tab over the plan six weeks old the seed
    /// curates, Goals met at its top with this week's rings, Bubbles' tank running behind it.
    ///
    /// The regions are Goals met's card, which the studio lifts out, and what sits under it.
    func testScreenshot02Plan() {
        launchScreenshot(.screenshotProgress, .premiumEntitlement)
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 15),
                      "Bubbles' tank never appeared")
        openTab(AccessibilityID.Tab.progress, label: "Progress", fallbackIndex: 1, timeout: 15)
        XCTAssertTrue(element(AccessibilityID.Progress.root).waitForExistence(timeout: 15),
                      "the Progress tab never appeared")
        // The frame is the plan, so a tab still waiting on its read - or showing the Connect
        // prompt for want of steps - is a failure rather than a quieter capture. Goals met's
        // heading only exists once the card draws the reader's goals.
        XCTAssertTrue(element(AccessibilityID.Progress.goalsMet).waitForExistence(timeout: 15),
                      "Goals met never counted the plan")
        XCTAssertTrue(element(AccessibilityID.Progress.planProgress).waitForExistence(timeout: 15),
                      "the plan never drew")
        MainActor.assumeIsolated { snapshot("02_Plan") }
        recordRegions(of: "02_Plan", [
            "goalsMetCard": AccessibilityID.Progress.goalsMetCard,
            "goalsMet": AccessibilityID.Progress.goalsMet,
            "plan": AccessibilityID.Progress.plan,
        ])
        captureWater(.plan)
    }

    /// 03_Collect - how much there is to collect: the Gallery at 12 of 32, over Open Water.
    ///
    /// The zoom-out pops three collected tiles out of the grid, so they have to be whole on the
    /// first screen, and the test fails if one is not. The grid draws the catalog in biome order,
    /// Freshwater then Amazon, which is what decides which tiles a phone's first screen holds
    /// (`collectTiles`).
    func testScreenshot03Collect() {
        launchScreenshot(.screenshotCollect, .premiumEntitlement)
        // No tank runs, so the app opens on the new-tank flow's theme step. Waiting for it first
        // means the tab bar is up before `openTab`'s short look for the tab's id.
        XCTAssertTrue(element(AccessibilityID.CreateTank.themeRoot).waitForExistence(timeout: 15),
                      "the app never opened on the theme step")
        // By the tab item's id where the device carries it - the iPad's tab bar, at the top, does,
        // and `tabBars` finds no Gallery button there - and by its position in the phone's tab
        // bar, which carries no id. The position is the fallback rather than the visible title,
        // since no language moves it.
        openTab(AccessibilityID.Tab.gallery, label: "Gallery", fallbackIndex: 2, timeout: 15)
        XCTAssertTrue(element(AccessibilityID.Gallery.root).waitForExistence(timeout: 15),
                      "gallery never appeared")
        // The iPad's first screen holds every biome, so it lifts four more tiles than a phone.
        let lifted = Self.collectTiles + (UIDevice.current.userInterfaceIdiom == .pad ? Self.collectTilesPad : [])
        let tiles = Dictionary(uniqueKeysWithValues: lifted.enumerated().map {
            ("tile\($0.offset + 1)", AccessibilityID.Gallery.cell($0.element))
        })
        // A folded iPhone Duo's short screen cuts the Amazon row off at its foot, so the grid is
        // lifted just far enough to show it whole. Every other device shows it whole already.
        liftWhole(Array(tiles.values))
        MainActor.assumeIsolated { snapshot("03_Collect") }
        let frames = recordRegions(of: "03_Collect", tiles)
        // A phone's tab bar floats over the bottom of the content, an iPad's sits across the top
        // above it, so only a bar in the lower half covers anything. A folded iPhone Duo's stands
        // upright down the right side, beside the content rather than over the bottom of it.
        let tabBar = Self.acrossTheScreen(frames.tabBar) ?? .zero
        let visibleBottom = tabBar.midY > app.frame.midY ? tabBar.minY : app.frame.maxY
        for (key, id) in tiles.sorted(by: { $0.key < $1.key }) {
            guard let tile = frames.elements[id] else { continue }
            XCTAssertLessThanOrEqual(tile.maxY, visibleBottom, "\(key), \(id), is not whole on the first screen")
        }
        captureWater(.collect)
    }

    /// The three tiles 03_Collect pops out of the grid, in order: species the seeded collection
    /// has raised (`AppLaunch.screenshotCollection`), each on the phone's first screen.
    ///
    /// A mammal, a ray and a fish: three kinds of animal, where three fish would only say
    /// "fish". The octopus and the firefly would have widened that further, but the grid puts the
    /// reef and Satoyama below the phone's first screen.
    ///
    /// The fish is the guppy rather than the betta: each
    /// popped tile is drawn larger over its own, so it has to have room around it, and on the
    /// phone the betta's has none. It sits mid-row with the Freshwater header's count above it,
    /// its neighbours' captions either side and the Amazon header under it, so any tile drawn
    /// much larger than the phone draws it cuts into text. The guppy's, at the end of the row,
    /// has nothing to its right, and the dolphin's and the stingray's have the grid's next row
    /// under them. The goldfish and betta stay visible in the grid beside the guppy.
    private static let collectTiles = ["river-dolphin", "river-stingray", "guppy"]

    /// The four more tiles 03_Collect lifts on the iPad, whose first screen holds the whole grid
    /// (`tile4` to `tile7`): one from each row the three leave still, at the Amazon row's end and
    /// from the reef and Satoyama, each with room around it in the iPad's grid.
    private static let collectTilesPad = ["poison-frog", "clownfish", "octopus", "genji-firefly"]

    /// 04_GrowUp - from hatchling to fully grown: **Goldie grown up**, the first tank finished on
    /// Day 5 at 40,000 steps, and as a second screen the Progress tab's Your companion card, which
    /// dates every stage of the ladder Goldie climbed, one a day.
    ///
    /// `screenshotPose` holds the grown goldfish still and skips the bloom replay, and
    /// `premiumEntitlement` keeps the hard paywall down: a finished tank is no running tank to the
    /// launch gate.
    ///
    /// The regions on the finished tank are its title, the creature and the button under it,
    /// which the studio places the card by; its subtitle and stats, which the search asset's
    /// payoff card is cut by; on the second screen, the card.
    func testScreenshot04GrowUp() {
        launchScreenshot(.screenshotGrowUp, .premiumEntitlement, .screenshotPose)
        XCTAssertTrue(element(AccessibilityID.Tank.completedRoot).waitForExistence(timeout: 15),
                      "the finished tank never appeared")
        XCTAssertTrue(element(AccessibilityID.Tank.creature).waitForExistence(timeout: 15),
                      "the posed creature never reported where it is")
        MainActor.assumeIsolated { snapshot("04_GrowUp") }
        recordRegions(of: "04_GrowUp", [
            "title": AccessibilityID.Tank.completedRoot,
            "creature": AccessibilityID.Tank.creature,
            "startNewTank": AccessibilityID.Tank.startNewTank,
            // The header and the stats, for the App Store search asset's payoff card.
            "subtitle": AccessibilityID.Tank.completedSubtitle,
            "stats": AccessibilityID.Tank.completedStats,
        ])

        // By position on the phone, as 03_Collect opens the Gallery: the position is the same in
        // every language, where the tab's title is not.
        openTab(AccessibilityID.Tab.progress, label: "Progress", fallbackIndex: 1, timeout: 15)
        XCTAssertTrue(element(AccessibilityID.Progress.root).waitForExistence(timeout: 15),
                      "the Progress tab never appeared")
        let card = element(AccessibilityID.Progress.companionCard)
        XCTAssertTrue(card.waitForExistence(timeout: 15), "Your companion never drew")
        // The ladder is hidden while the card waits for the tank's days, and every stage it then
        // draws reads out the day it was reached - so a stage whose words carry a digit is a card
        // that has its days, in any language.
        let dated = card.descendants(matching: .any)
            .matching(NSPredicate(format: "label MATCHES %@", ".*[0-9].*"))
            .firstMatch
        XCTAssertTrue(dated.waitForExistence(timeout: 15), "Your companion never dated Goldie's stages")
        bringWhollyOnScreen(AccessibilityID.Progress.companionCard)
        capturePart("card", of: "04_GrowUp", regions: ["card": AccessibilityID.Progress.companionCard])
        captureWater(.growUp)
    }

    /// 05_NoStreaks - miss a day and lose nothing: the onboarding tour's page on how Pixfin works
    /// differently, opened straight on it over the answers the seed writes, so *"I broke my streak
    /// and gave up"* leads both of its cards. Firefly dusk behind it: the water of the tour's chosen
    /// companion, a genji firefly.
    ///
    /// The regions are the two cards, Pixfin's title, and the streak line on each, which the
    /// seed's flag marks for the capture; the studio lifts out Pixfin's title and streak line.
    func testScreenshot05NoStreaks() {
        launchScreenshot(.screenshotNoStreaks, onboardingSeen: false, value: (.onboardingPage, "different"))
        XCTAssertTrue(element(AccessibilityID.Onboarding.page("different")).waitForExistence(timeout: 15),
                      "the tour never opened on its different page")
        let pixfinStreak = AccessibilityID.Onboarding.differentLine(
            card: AccessibilityID.Onboarding.differentPixfin, reason: "streak"
        )
        XCTAssertTrue(element(pixfinStreak).waitForExistence(timeout: 15),
                      "Pixfin's card never drew its streak line")
        MainActor.assumeIsolated { snapshot("05_NoStreaks") }
        recordRegions(of: "05_NoStreaks", [
            "pixfinTitle": AccessibilityID.Onboarding.differentTitle(card: AccessibilityID.Onboarding.differentPixfin),
            "pixfinStreak": pixfinStreak,
            "pixfinCard": AccessibilityID.Onboarding.differentPixfin,
            "mostAppsStreak": AccessibilityID.Onboarding.differentLine(
                card: AccessibilityID.Onboarding.differentMostApps, reason: "streak"
            ),
            "mostAppsCard": AccessibilityID.Onboarding.differentMostApps,
        ])
        captureWater(.noStreaks)
    }

    /// 06_Glance - your fish, always with you: **Sunny the clownfish**'s tank on the Home tab, a
    /// sub-adult on Day 10 with today's walk under the bar, and as a second screen the
    /// home-screen widget and an Apple Watch, both drawn by the app and both showing that tank
    /// (`GlanceShowcaseFixture`, which the seed seats it from), for the studio to lay over the
    /// phone.
    ///
    /// `screenshotPose` holds the creature still where the capture records its frame, and
    /// `premiumEntitlement` keeps the hard paywall down through the StoreKit reconcile.
    ///
    /// The regions on the tank are the places the studio lays the two surfaces over; on the
    /// second screen, the widget's tile and the watch's whole bezel artwork, which the studio
    /// cuts by the artwork's own alpha.
    func testScreenshot06Glance() {
        launchScreenshot(.screenshotGlance, .premiumEntitlement, .screenshotPose)
        // Today's walk is what the widget and the watch show beside the creature, so a tank
        // still waiting on its read is a failure rather than a quieter capture.
        XCTAssertTrue(element(AccessibilityID.Tank.dailyWalk).waitForExistence(timeout: 15),
                      "today's walk never drew under Sunny's bar")
        XCTAssertTrue(element(AccessibilityID.Tank.creature).waitForExistence(timeout: 15),
                      "the posed creature never reported where it is")
        MainActor.assumeIsolated { snapshot("06_Glance") }
        recordRegions(of: "06_Glance", [
            "creature": AccessibilityID.Tank.creature,
            "name": AccessibilityID.Tank.creatureName,
            "dayLine": AccessibilityID.Tank.root,
            "stepsBar": AccessibilityID.Tank.stepsBar,
            "dailyWalk": AccessibilityID.Tank.dailyWalk,
        ])

        captureWebTank("06_Glance")

        // The widget and the watch are another process and another device, so the app draws
        // them on a screen of their own, relaunched into it.
        app.launchArguments += UITestLaunchArgument.screenshotGlances.launchArguments
        app.launch()
        XCTAssertTrue(element(AccessibilityID.GlanceShowcase.root).waitForExistence(timeout: 15),
                      "the widget and the watch never appeared")
        XCTAssertTrue(element(AccessibilityID.GlanceShowcase.watch).waitForExistence(timeout: 15),
                      "the watch never reported where it is")
        // Give the screen the settle snapshot gives a frame before it is captured.
        sleep(1)
        capturePart("glances", of: "06_Glance", regions: [
            "widget": AccessibilityID.GlanceShowcase.widget,
            "watch": AccessibilityID.GlanceShowcase.watch,
        ])
        captureWater(.glance)
    }

    /// 07_Facts - real animals, real facts: the **moon jellyfish**'s encyclopedia entry at its
    /// top, its photograph whole, reached the way a reader reaches it - the Gallery's Browse all
    /// species, then the jellyfish's row - over 03_Collect's collection, so the entry's line about
    /// the reader's collection agrees with the Gallery the deck shows. As a second screen, the
    /// same entry scrolled down to the fact the studio lifts out (`factsFact`).
    ///
    /// The fact is a second screen rather than the frame's own because an entry runs a long
    /// description between its photograph and its facts: a phone scrolled far enough to show a
    /// fact has scrolled the photograph away, and the photograph is the frame's real animal.
    ///
    /// The regions on the entry's top are the species' name, which the studio lays the fact just
    /// above, over the bottom of the photograph, the "Did you know?" heading, and the fact itself,
    /// which is below the screen on a phone; on the second screen, the fact.
    func testScreenshot07Facts() {
        launchScreenshot(.screenshotCollect, .premiumEntitlement)
        XCTAssertTrue(element(AccessibilityID.CreateTank.themeRoot).waitForExistence(timeout: 15),
                      "the app never opened on the theme step")
        openTab(AccessibilityID.Tab.gallery, label: "Gallery", fallbackIndex: 2, timeout: 15)
        XCTAssertTrue(element(AccessibilityID.Gallery.root).waitForExistence(timeout: 15),
                      "gallery never appeared")
        tapButton(AccessibilityID.Gallery.browseAllSpecies, timeout: 15)
        XCTAssertTrue(element(AccessibilityID.Encyclopedia.root).waitForExistence(timeout: 15),
                      "the encyclopedia never appeared")
        tapButton(AccessibilityID.Encyclopedia.speciesCell(Self.factsSpecies), timeout: 15)
        XCTAssertTrue(element(AccessibilityID.Encyclopedia.speciesDetail).waitForExistence(timeout: 15),
                      "the \(Self.factsSpecies) entry never opened")
        XCTAssertTrue(element(AccessibilityID.Encyclopedia.didYouKnow).waitForExistence(timeout: 15),
                      "the entry never drew its facts")
        let fact = AccessibilityID.Encyclopedia.fact(Self.factsFact)
        MainActor.assumeIsolated { snapshot("07_Facts") }
        // The fact is recorded here too: an iPad's entry has its facts on screen at its top,
        // where a phone's runs them below the screen and this region with them.
        recordRegions(of: "07_Facts", [
            "name": AccessibilityID.Encyclopedia.speciesName,
            "didYouKnow": AccessibilityID.Encyclopedia.didYouKnow,
            "fact": fact,
        ])

        bringWhollyOnScreen(fact)
        capturePart("fact", of: "07_Facts", regions: ["fact": fact])
        captureWater(.facts)
    }

    /// The species 07_Facts opens, and which of its three facts the studio lifts out.
    ///
    /// The moon jellyfish, for a photograph that holds up at the size the phone draws it - a
    /// glowing bell in open water - and a fact that lands in a dozen words: *"Jellyfish are over
    /// 95% water and have no brain, heart, or bones."* It is also the first of its three, so it
    /// sits closest to the photograph on the page.
    private static let factsSpecies = "jellyfish"
    private static let factsFact = 1

    // MARK: - Watch deck

    /// 08_WatchGlance - the watch deck's only frame: the tank glance, starring **Sunny the
    /// clownfish on the reef** (`GlanceShowcaseFixture`, the tank 06_Glance shows too) with an
    /// open ring for today's walk.
    ///
    /// The glance is the whole watch app, which is also why the showcase draws no page dots.
    ///
    /// No `premiumEntitlement`: the watch page doesn't gate on entitlement, so the frame renders
    /// identically on either tier.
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
    ///
    /// `onboardingSeen: false` leaves the tour up instead, for a frame of one of its pages.
    private func launchScreenshot(
        _ flags: UITestLaunchArgument...,
        onboardingSeen: Bool = true,
        value: (key: UITestLaunchValue, value: String)? = nil
    ) {
        var args = UITestLaunchArgument.uiTestRun.launchArguments
        if onboardingSeen {
            args += UITestLaunchArgument.completeOnboarding.launchArguments
        }
        for flag in flags { args += flag.launchArguments }
        if let value { args += value.key.launchArguments(value.value) }
        app.launchArguments += args
        app.launch()
    }

    // MARK: - What the studio needs beside a capture

    /// Records where `elements` sit on the screen just captured as `name`, keyed by the name the
    /// studio cuts each one by, files it beside that capture, and returns what it read: each
    /// element's frame by id, and the tab bar's.
    ///
    /// Read after the capture rather than before, so the frames describe the picture that was
    /// taken. Each one is the element's frame in points; the screen's size is in points too, so
    /// the studio scales both by the PNG's own pixel size rather than assuming a device's scale.
    ///
    /// **One snapshot of the accessibility tree for all of them.** Asking for each element in
    /// turn makes XCUITest walk the whole tree twice per element - once to find it, once to read
    /// its frame - which costs seconds apiece on a screen with a live scene or a full grid, and
    /// this runs on every pass of every language.
    @discardableResult
    private func recordRegions(of name: String, _ elements: [String: String],
                               file: StaticString = #filePath,
                               line: UInt = #line) -> OnScreen {
        let found = framesOnScreen(of: Set(elements.values))
        var regions: [String: CaptureRegions.Region] = [:]
        for (key, id) in elements {
            guard let frame = found.elements[id] else {
                XCTFail("\(id) was not on screen for \(name)'s regions", file: file, line: line)
                continue
            }
            regions[key] = CaptureRegions.Region(element: id, frame: frame)
        }
        let record = CaptureRegions(screen: app.frame.size, regions: regions)
        MainActor.assumeIsolated {
            CaptureExtras.write(record.json, to: CaptureExtras.languageFile("\(name).json"))
        }
        return found
    }

    /// What one snapshot of the screen says: each element's frame by id, and the bars' frames.
    private struct OnScreen {
        var elements: [String: CGRect] = [:]
        var tabBar: CGRect?
        var navigationBar: CGRect?
    }

    /// The frames of the elements carrying `ids`, and of the first tab bar and navigation bar,
    /// from one snapshot of the app's accessibility tree, walked breadth first so an id's first
    /// match wins as it does for a query.
    private func framesOnScreen(of ids: Set<String>) -> OnScreen {
        guard let root = try? app.snapshot() else { return OnScreen() }
        var found = OnScreen()
        var queue: [XCUIElementSnapshot] = [root]
        var index = 0
        while index < queue.count {
            let node = queue[index]
            index += 1
            if ids.contains(node.identifier), found.elements[node.identifier] == nil {
                found.elements[node.identifier] = node.frame
            }
            if found.tabBar == nil, node.elementType == .tabBar {
                found.tabBar = node.frame
            }
            if found.navigationBar == nil, node.elementType == .navigationBar {
                found.navigationBar = node.frame
            }
            queue.append(contentsOf: node.children)
        }
        return found
    }

    /// Scrolls the content up just far enough that every element in `ids` ends whole above a tab
    /// bar running across the foot of the screen, or the screen's own foot - and not at all when
    /// they already do. For a frame whose first screen is the point, on a screen too short for it.
    private func liftWhole(_ ids: [String]) {
        let margin: CGFloat = 16
        let found = framesOnScreen(of: Set(ids))
        let tabBar = Self.acrossTheScreen(found.tabBar) ?? .zero
        let bottom = tabBar.midY > app.frame.midY ? tabBar.minY : app.frame.maxY
        let lowest = ids.compactMap { found.elements[$0]?.maxY }.max() ?? 0
        guard lowest > bottom else { return }
        let rise = lowest - bottom + margin
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        let end = start.withOffset(CGVector(dx: 0, dy: -rise))
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.5)
    }

    /// A tab bar that runs across the screen, which is the only kind that covers a band of it top
    /// to bottom: nil for one standing upright, as a folded iPhone Duo's does down its right side.
    private static func acrossTheScreen(_ tabBar: CGRect?) -> CGRect? {
        guard let tabBar, tabBar.width > tabBar.height else { return nil }
        return tabBar
    }

    /// Scrolls until the element carrying `id` is whole on screen: below the navigation bar, and
    /// above a phone's tab bar, which floats over the bottom of the content - an iPad's sits across
    /// the top. For a second screen whose zoom-out is that element, which has to be cut whole and
    /// with nothing laid over it.
    ///
    /// Each move brings the element's middle to the middle of the room between the bars, rather
    /// than just past their edge: a scroll view takes a drag of a few points as a touch rather than
    /// a scroll, and a move that small is exactly what the edge asks for when the element is
    /// nearly in. Each is a drag held still at its end, so the content stops where it is let go
    /// rather than flinging on past it.
    private func bringWhollyOnScreen(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let margin: CGFloat = 24
        for _ in 0..<5 {
            let found = framesOnScreen(of: [id])
            guard let frame = found.elements[id] else {
                XCTFail("\(id) was not on screen to scroll to", file: file, line: line)
                return
            }
            let screen = app.frame
            let tabBar = Self.acrossTheScreen(found.tabBar) ?? .zero
            let top = max(found.navigationBar?.maxY ?? 0, tabBar.midY < screen.midY ? tabBar.maxY : 0) + margin
            let bottom = (tabBar.midY > screen.midY ? tabBar.minY : screen.maxY) - margin
            if frame.minY >= top && frame.maxY <= bottom { return }
            let rise = frame.midY - (top + bottom) / 2
            guard abs(rise) > 20, frame.height <= bottom - top else { break }
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            let end = start.withOffset(CGVector(dx: 0, dy: -rise))
            start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.5)
        }
        XCTFail("\(id) never came wholly on screen", file: file, line: line)
    }

    /// Captures the screen as it is now as a second screen of `frame`, named `part`, with the
    /// regions of `elements` on it: for a frame whose zoom-out is cut from another screen than
    /// the one in its phone. Call it after the frame's own `snapshot(_:)`, once the test has
    /// navigated to the second screen.
    private func capturePart(_ part: String, of frame: String, regions elements: [String: String]) {
        let screen = XCUIScreen.main.screenshot()
        MainActor.assumeIsolated {
            CaptureExtras.write(screen.pngRepresentation, to: CaptureExtras.languageFile("\(frame)+\(part).png"))
        }
        recordRegions(of: "\(frame)+\(part)", elements)
    }

    /// Relaunches the same tank with the web pose and files it beside the App Store capture.
    private func captureWebTank(_ frame: String, waitingFor additionalID: String? = nil) {
        let target = MainActor.assumeIsolated {
            // Match the iPhone deck in the Snapfile. The website uses this device's bezel.
            CaptureExtras.device == "iPhone 18 Pro Max" ? CaptureExtras.languageFile("\(frame)+web.png") : nil
        }
        guard let target else { return }

        let originalArguments = app.launchArguments
        defer { app.launchArguments = originalArguments }
        app.launchArguments += UITestLaunchArgument.screenshotWebTank.launchArguments
        app.launch()
        XCTAssertTrue(element(AccessibilityID.Tank.dailyWalk).waitForExistence(timeout: 15),
                      "today's walk never appeared for the web capture of \(frame)")
        if let additionalID {
            XCTAssertTrue(element(additionalID).waitForExistence(timeout: 15),
                          "\(additionalID) never appeared for the web capture of \(frame)")
        }
        XCTAssertTrue(element(AccessibilityID.Tank.creature).waitForExistence(timeout: 15),
                      "the creature never reported its centered web pose for \(frame)")
        // Give the screen the same settle time as snapshot.
        sleep(1)
        let screen = XCUIScreen.main.screenshot()
        MainActor.assumeIsolated { CaptureExtras.write(screen.pngRepresentation, to: target) }
    }

    /// Captures `water`, the background behind its frame, drawn alone by the app
    /// (`WaterShowcaseView`) - unless an earlier pass of this run already captured it on this
    /// device. Water has no words, so one capture per device serves every language; the lane
    /// clears the cache before each run, so a run always takes its own.
    ///
    /// Relaunches the app, so it comes last in a frame's test, after everything else it captures.
    private func captureWater(_ water: ScreenshotWater, file: StaticString = #filePath, line: UInt = #line) {
        let target = MainActor.assumeIsolated { CaptureExtras.waterFile(water) }
        guard let target, !FileManager.default.fileExists(atPath: target.path) else { return }
        app.launchArguments += UITestLaunchValue.screenshotWater.launchArguments(water.rawValue)
        app.launch()
        XCTAssertTrue(element(AccessibilityID.WaterShowcase.root).waitForExistence(timeout: 15),
                      "\(water.rawValue)'s water never appeared", file: file, line: line)
        // The status bar hides on the first layout pass; give it the settle snapshot gives a frame.
        sleep(1)
        let screen = XCUIScreen.main.screenshot()
        MainActor.assumeIsolated { CaptureExtras.write(screen.pngRepresentation, to: target) }
    }
}

/// The regions file a capture is filed with: the screen's size in points, and each element's
/// frame on it, keyed by the name the studio cuts it by.
private struct CaptureRegions: Encodable {

    struct Size: Encodable {
        let width: Double
        let height: Double
    }

    struct Region: Encodable {
        /// The accessibility id the frame was read from.
        let element: String
        let x: Double
        let y: Double
        let width: Double
        let height: Double

        init(element: String, frame: CGRect) {
            self.element = element
            x = frame.minX
            y = frame.minY
            width = frame.width
            height = frame.height
        }
    }

    let screen: Size
    let regions: [String: Region]

    init(screen: CGSize, regions: [String: Region]) {
        self.screen = Size(width: screen.width, height: screen.height)
        self.regions = regions
    }

    var json: Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return (try? encoder.encode(self)) ?? Data()
    }
}

/// Where the suite writes what snapshot does not collect: `pixfin/` in snapshot's cache on the
/// Mac, beside its own `screenshots` folder rather than in it, since snapshot empties that after
/// every pass. The `screenshots` lane files everything here once the run is done.
///
///     pixfin/<language>/<device>-01_Walk.json            the regions of a capture
///     pixfin/<language>/<device>-04_GrowUp+card.png      a second screen of a frame
///     pixfin/<language>/<device>-04_GrowUp+card.json     its regions
///     pixfin/water/<device>-01_Walk.png                  the water behind a frame
///
/// Keep the layout in step with `file_capture_extras!` in the Fastfile, which parses it.
@MainActor
private enum CaptureExtras {

    /// `pixfin/` in snapshot's cache, or nil outside a fastlane run: with no language to file a
    /// capture under, nothing is written.
    static var root: URL? {
        guard language != nil else { return nil }
        return Snapshot.cacheDirectory?.appendingPathComponent("pixfin", isDirectory: true)
    }

    /// The folder snapshot files this pass's captures under: the locale it was given when it was
    /// given one, and its language otherwise - `locale || language`, as snapshot names it.
    static var language: String? {
        let locale = Snapshot.cacheDirectory
            .flatMap { try? String(contentsOf: $0.appendingPathComponent("locale.txt"), encoding: .utf8) }?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let name = locale.isEmpty ? Snapshot.deviceLanguage : locale
        return name.isEmpty ? nil : name
    }

    /// The prefix snapshot gives this device's captures, which tells the lane whose they are.
    static var device: String? {
        guard var name = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] else { return nil }
        // Parallel runs clone the simulator, and snapshot strips the clone's prefix the same way.
        if let clone = name.range(of: #"Clone [0-9]+ of "#, options: .regularExpression) {
            name.removeSubrange(clone)
        }
        return name
    }

    /// A file of this pass's language, named after this device.
    static func languageFile(_ name: String) -> URL? {
        guard let root, let language, let device else { return nil }
        return root.appendingPathComponent(language, isDirectory: true).appendingPathComponent("\(device)-\(name)")
    }

    /// `water`'s capture on this device.
    static func waterFile(_ water: ScreenshotWater) -> URL? {
        guard let root, let device else { return nil }
        return root.appendingPathComponent("water", isDirectory: true)
            .appendingPathComponent("\(device)-\(water.rawValue).png")
    }

    static func write(_ data: Data, to url: URL?) {
        guard let url else { return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        } catch {
            XCTFail("Couldn't write \(url.lastPathComponent): \(error.localizedDescription)")
        }
    }
}
