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
/// app-side in `AppLaunch.seedScreenshotStateIfRequested`), or swaps the app for a showcase
/// screen, and calls `snapshot(_:)`. The tests are device- and locale-agnostic, so the same
/// functions produce every device x language set with no branching. Beside the capture, a
/// frame's test records what the studio cuts and draws from it:
///
/// - **Regions** (`recordRegions`): where the elements the studio cuts, covers or places by sit
///   on the screen, read by accessibility id, in points, with the screen's own size in points so
///   the studio scales by the PNG's pixels. Filed as `<frame>.json` beside the frame's PNG.
/// - **Second screens** (`capturePart`): a frame that draws from more than one screen captures
///   the others in the same test, as parts of the frame rather than frames of their own, filed as
///   `<frame>/<part>.png` with their regions beside them. In a folder, because every PNG directly
///   in a deck folder is a frame to the upload, the pruning and the studio.
///
/// snapshot collects only its own PNGs, and empties its cache folder after every pass, so
/// these go to `pixfin/` beside that folder in the same cache, reached the way SnapshotHelper
/// reaches it (`SIMULATOR_HOST_HOME`); the lane files them once the run is done. Outside a
/// fastlane run there is no language to file them under, and nothing is written.
///
/// **Locale-agnostic means id-only, and it is a live constraint rather than a nicety.**
/// snapshot relaunches the app under `-AppleLanguages` / `-AppleLocale` for each language, so a
/// selector that matched visible English text would stop resolving in the other eight.
/// Everything here goes through `AccessibilityID`; the tabs pass an explicit `fallbackIndex`.
///
/// The frames the suite captures (the deck's 01_Walk and 07_Health are the studio's alone):
///   02_Grow      - Goldie the goldfish on Day 4 of a first tank, Pixfin's line up and the
///                  creature raised for it; the studio puts this screen in the walker's hand
///   03_Plan      - the Progress tab over a plan six weeks old, today's ring part walked
///   04_Collect   - the Gallery at 12 of 32, Goldie's goldfish raised twice
///   05_Memories  - three memory share cards, each alone (the frame, then card2 and card3)
///   06_Glance    - the home-screen widget and an Apple Watch, Sunny the clownfish's tank,
///                  and the same with Bubbles the moon jellyfish for the header (jelly)
///
/// Plus the **watch deck** - its own App Store screenshot slot at its own pixel size, so its
/// one frame is cropped out of the capture rather than filed beside it:
///   08_WatchGlance - Sunny the clownfish on the reef, the wrist's tank glance
///
/// The frames before this set - 01_Walk, 02_Plan, 03_Collect, 04_GrowUp, 05_NoStreaks,
/// 06_Glance's tank and 07_Facts, the reef deck's - retired with their seeds on 2026-11-25.
///
/// Needs `SnapshotHelper.swift` in this target (provides `setupSnapshot` / `snapshot`).
final class ScreenshotUITests: PixfinUITestCase {

    override func setUpWithError() throws {
        try super.setUpWithError()
        // fastlane snapshot: configure the shared `app` so `snapshot(_:)` saves into the capture
        // directory. MUST run before `app.launch()`.
        //
        // SnapshotHelper (v1.30+) marks `setupSnapshot`/`snapshot` `@MainActor`, but this UI-test
        // target is nonisolated by default (Swift 5, no MainActor default isolation) - like every
        // other suite here. XCUITest runs its lifecycle + test bodies on the main thread, so
        // bridge to the main actor with `MainActor.assumeIsolated` rather than annotating the
        // class/methods `@MainActor`.
        MainActor.assumeIsolated {
            setupSnapshot(app)
        }
    }

    /// 02_Grow - every walk grows your fish: **Goldie the goldfish** on Day 4 of a first tank, a
    /// sub-adult a day's walk from its next stage, with **Pixfin's line up** and the creature raised
    /// to the top of the water for it, under a clear daytime sky.
    ///
    /// `screenshotPose` holds the creature still and makes the scene report where it draws it,
    /// `screenshotDiverHello` puts the line up and holds it, and `premiumEntitlement` keeps the hard
    /// paywall down through the StoreKit reconcile.
    ///
    /// The regions are the line, which the studio lays Pixfin's speech bubble over, the diver,
    /// which its large Pixfin stands over, the creature and the steps panel.
    func testScreenshot02Grow() {
        app.launchArguments += UITestLaunchValue.weatherCondition.launchArguments("clear")
        app.launchArguments += UITestLaunchValue.weatherTime.launchArguments("day")
        launchScreenshot(.screenshotGrow, .premiumEntitlement, .screenshotPose, .screenshotDiverHello)
        XCTAssertTrue(element(AccessibilityID.Tank.dailyWalk).waitForExistence(timeout: 15),
                      "today's walk never drew under Goldie's bar")
        XCTAssertTrue(element(AccessibilityID.Tank.diverLine).waitForExistence(timeout: 15),
                      "Pixfin's line never came up")
        XCTAssertTrue(element(AccessibilityID.Tank.creature).waitForExistence(timeout: 15),
                      "the posed creature never reported where it is")
        // The line comes in a word at a time and the creature glides up for it: give both the
        // time to settle before the capture.
        sleep(4)
        MainActor.assumeIsolated { snapshot("02_Grow") }
        recordRegions(of: "02_Grow", [
            "diverLine": AccessibilityID.Tank.diverLine,
            "diver": AccessibilityID.Tank.diverVisit,
            "creature": AccessibilityID.Tank.creature,
            "stepsBar": AccessibilityID.Tank.stepsBar,
            "dailyWalk": AccessibilityID.Tank.dailyWalk,
        ])
    }

    /// 03_Plan - walk a little more every week: the Progress tab over the plan six weeks old the
    /// seed curates, Goals met at its top, today's ring three quarters of the way round
    /// (`screenshotTodayPartWalked`), Bubbles' tank running behind it.
    ///
    /// The regions are Goals met's card, which the studio lifts out, and what sits under it.
    func testScreenshot03Plan() {
        launchScreenshot(.screenshotProgress, .screenshotTodayPartWalked, .premiumEntitlement)
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 15),
                      "Bubbles' tank never appeared")
        openTab(AccessibilityID.Tab.progress, label: "Progress", fallbackIndex: 1, timeout: 15)
        XCTAssertTrue(element(AccessibilityID.Progress.root).waitForExistence(timeout: 15),
                      "the Progress tab never appeared")
        // The frame is the plan, so a tab still waiting on its read - or showing the Connect
        // prompt for want of steps - is a failure rather than a quieter capture.
        XCTAssertTrue(element(AccessibilityID.Progress.goalsMet).waitForExistence(timeout: 15),
                      "Goals met never counted the plan")
        XCTAssertTrue(element(AccessibilityID.Progress.planProgress).waitForExistence(timeout: 15),
                      "the plan never drew")
        MainActor.assumeIsolated { snapshot("03_Plan") }
        recordRegions(of: "03_Plan", [
            "goalsMetCard": AccessibilityID.Progress.goalsMetCard,
            "goalsMet": AccessibilityID.Progress.goalsMet,
            "plan": AccessibilityID.Progress.plan,
        ])
    }

    /// 04_Collect - raise and collect 32 real creatures: the Gallery at 12 of 32.
    ///
    /// The studio lifts collected tiles off the grid as cards - the guppy, the river stingray and
    /// the river dolphin, and on the iPad, whose first screen holds every biome, four more - and
    /// the product page header cuts the Freshwater row's goldfish, betta and guppy, so all of
    /// them have to be whole on the first screen, and the test fails if one is not.
    func testScreenshot04Collect() {
        launchScreenshot(.screenshotCollect, .premiumEntitlement)
        // No tank runs, so the app opens on the new-tank flow's theme step. Waiting for it first
        // means the tab bar is up before `openTab`'s short look for the tab's id.
        XCTAssertTrue(element(AccessibilityID.CreateTank.themeRoot).waitForExistence(timeout: 15),
                      "the app never opened on the theme step")
        openTab(AccessibilityID.Tab.gallery, label: "Gallery", fallbackIndex: 2, timeout: 15)
        XCTAssertTrue(element(AccessibilityID.Gallery.root).waitForExistence(timeout: 15),
                      "gallery never appeared")
        let species = Self.collectTiles + (UIDevice.current.userInterfaceIdiom == .pad ? Self.collectTilesPad : [])
        let tiles = Dictionary(uniqueKeysWithValues: species.map { ($0, AccessibilityID.Gallery.cell($0)) })
        // A folded iPhone Duo's short screen may cut the row off at its foot, so the grid is
        // lifted just far enough to show it whole. Every other device shows it whole already.
        liftWhole(Array(tiles.values))
        MainActor.assumeIsolated { snapshot("04_Collect") }
        let frames = recordRegions(of: "04_Collect", tiles)
        // A phone's tab bar floats over the bottom of the content, an iPad's sits across the top
        // above it, so only a bar in the lower half covers anything. A folded iPhone Duo's stands
        // upright down the right side, beside the content rather than over the bottom of it.
        let tabBar = Self.acrossTheScreen(frames.tabBar) ?? .zero
        let visibleBottom = tabBar.midY > app.frame.midY ? tabBar.minY : app.frame.maxY
        for (key, id) in tiles.sorted(by: { $0.key < $1.key }) {
            guard let tile = frames.elements[id] else { continue }
            XCTAssertLessThanOrEqual(tile.maxY, visibleBottom, "\(key), \(id), is not whole on the first screen")
        }
    }

    /// The tiles 04_Collect and the header cut, by species: the Freshwater row the grid opens on,
    /// whose goldfish, betta and guppy the header shows, and the Amazon row's river stingray and
    /// river dolphin, which the frame lifts with the guppy - a fish, a ray and a mammal. The
    /// seeded collection (`AppLaunch.screenshotCollection`) has raised every one of them.
    private static let collectTiles = ["goldfish", "betta", "guppy", "river-stingray", "river-dolphin"]

    /// The four more tiles 04_Collect lifts on the iPad, whose first screen holds the whole grid:
    /// one from each row the three leave still, at the Amazon row's end and from the reef and
    /// Satoyama, each with room around it in the iPad's grid.
    private static let collectTilesPad = ["poison-frog", "clownfish", "octopus", "genji-firefly"]

    /// 05_Memories - every walk becomes a memory: three memory share cards, the app's own, each
    /// drawn alone (`MemoryShowcaseView`) from a seeded memory and its photo. Card 1, the park,
    /// is the frame's own capture; cards 2 and 3 are its second screens, each a relaunch.
    func testScreenshot05Memories() {
        let base = app.launchArguments
        launchScreenshot(value: (.screenshotMemory, "1"))
        waitForMemoryCard()
        MainActor.assumeIsolated { snapshot("05_Memories") }
        recordRegions(of: "05_Memories", ["card": AccessibilityID.MemoryShowcase.card])
        for card in ["2", "3"] {
            app.launchArguments = base
            launchScreenshot(value: (.screenshotMemory, card))
            waitForMemoryCard()
            capturePart("card\(card)", of: "05_Memories", regions: ["card": AccessibilityID.MemoryShowcase.card])
        }
    }

    private func waitForMemoryCard(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element(AccessibilityID.MemoryShowcase.card).waitForExistence(timeout: 15),
                      "the memory card never appeared", file: file, line: line)
        // Give the photo the settle snapshot gives a frame before it is captured.
        sleep(1)
    }

    /// 06_Glance - on your Home Screen, on your wrist: the home-screen widget and an Apple Watch,
    /// both drawn by the app and both showing **Sunny the clownfish**'s tank
    /// (`GlanceShowcaseFixture`), on black, for the studio to cut out. Then the same screen with
    /// **Bubbles the moon jellyfish** (`jelly`), whose widget the product page header shows.
    ///
    /// The regions are the widget's tile and the watch's whole bezel artwork, which the studio
    /// cuts by the artwork's own alpha.
    func testScreenshot06Glance() {
        let base = app.launchArguments
        launchScreenshot(.screenshotGlances)
        waitForGlances()
        MainActor.assumeIsolated { snapshot("06_Glance") }
        recordRegions(of: "06_Glance", [
            "widget": AccessibilityID.GlanceShowcase.widget,
            "watch": AccessibilityID.GlanceShowcase.watch,
        ])

        app.launchArguments = base
        launchScreenshot(.screenshotGlances, value: (.screenshotGlanceSubject, "bubbles"))
        waitForGlances()
        capturePart("jelly", of: "06_Glance", regions: [
            "widget": AccessibilityID.GlanceShowcase.widget,
            "watch": AccessibilityID.GlanceShowcase.watch,
        ])
    }

    private func waitForGlances(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element(AccessibilityID.GlanceShowcase.root).waitForExistence(timeout: 15),
                      "the widget and the watch never appeared", file: file, line: line)
        XCTAssertTrue(element(AccessibilityID.GlanceShowcase.watch).waitForExistence(timeout: 15),
                      "the watch never reported where it is", file: file, line: line)
        // Give the screen the settle snapshot gives a frame before it is captured.
        sleep(1)
    }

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

    /// Captures the screen as it is now as a second screen of `frame`, named `part`, with the
    /// regions of `elements` on it: for a frame the studio draws from more than one screen. Call it
    /// after the frame's own `snapshot(_:)`, once the test has reached the second screen.
    private func capturePart(_ part: String, of frame: String, regions elements: [String: String]) {
        let screen = XCUIScreen.main.screenshot()
        MainActor.assumeIsolated {
            CaptureExtras.write(screen.pngRepresentation, to: CaptureExtras.languageFile("\(frame)+\(part).png"))
        }
        recordRegions(of: "\(frame)+\(part)", elements)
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
///     pixfin/<language>/<device>-02_Grow.json            the regions of a capture
///     pixfin/<language>/<device>-05_Memories+card2.png   a second screen of a frame
///     pixfin/<language>/<device>-05_Memories+card2.json  its regions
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
