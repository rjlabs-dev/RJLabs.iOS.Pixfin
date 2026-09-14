import Models
import SharedUI
import XCTest

/// End-to-end tests for the **Gallery tab** - the species collection grid, its free-tier cap
/// banner, the three destinations a cell can route to, and the "Browse all species" link.
///
/// **A cell is a species, not a creature.** The grid draws all 32 catalog species from the first
/// launch, so "no cells" is never a valid state and positional selection is meaningless - cells
/// are addressed by `Species.id` (`Gallery.cell(_:)` / `Gallery.lockedCell(_:)`).
///
/// DEBUG launches seed all 32 species across 47 records, so the default launch lands on a
/// populated, free-tier gallery: Freshwater's three cells are collected and reachable, the four
/// premium biomes are locked, and the roster is past the 3-creature cap so the banner shows.
/// `premium: true` unlocks every biome; `emptyGallery: true` leaves every cell un-raised.
///
/// **Every collected cell routes to the per-species roster**, however many creatures it holds,
/// and the creature's entry is one row further in. **Eight species are raised more than once** -
/// goldfish 5, betta, clownfish, guppy and koi 3, and seahorse, jellyfish and angelfish 2 apiece
/// - so those are the cells whose roster holds a choice. Blue-tang is the single-record cell
/// these tests reach for; betta was, then guppy, and each lost the role when the seed's
/// repeat-raisings block gave it another creature. Re-check that block before picking a species
/// for a single- or multi-record path.
final class GalleryUITests: PixfinUITestCase {

    /// The grid draws every biome, not just the collected part of it - that whole-catalog view is
    /// the point of the rework, and the thing the old creature roster could not show.
    func testGalleryShowsEveryBiomeSection() {
        openGallery()

        for theme in SpeciesTheme.allCases {
            let section = element(AccessibilityID.Gallery.section(theme))
            scrollIntoView(section)
            XCTAssertTrue(section.waitForExistence(timeout: 5),
                          "Missing the \(theme) section from the collection grid")
        }
    }

    /// A species with exactly **one** creature opens the roster too - the same two-hop path as a
    /// species with five. It used to skip straight to the entry, which made two identical-looking
    /// cells behave differently and hid the "Raised 1 time" header. Blue-tang, because it is one
    /// of the three species the seed still raises exactly once; every Freshwater cell now holds
    /// several, the guppy included since it went to five colour morphs.
    ///
    /// Premium, because the seed is 47 records and a free user keeps 3: Azure the blue-tang is
    /// 208 days back, well past the cap, and Tropical Reef is a paid biome besides - so on the
    /// free tier that one row would arrive veiled behind both gates and this would be testing
    /// them rather than the navigation.
    func testSingleCreatureCellOpensRosterThenEntry() {
        let gallery = openGallery(premium: true)

        tapCell(AccessibilityID.Gallery.cell("blue-tang"))

        let roster = element(AccessibilityID.SpeciesRoster.root)
        XCTAssertTrue(roster.waitForExistence(timeout: 5),
                      "A cell holding one creature did not open the species roster")
        assertCount(elements(AccessibilityID.SpeciesRoster.row), equals: 1)

        tapAny(AccessibilityID.SpeciesRoster.row)
        let detail = element(AccessibilityID.GalleryEntry.root)
        XCTAssertTrue(detail.waitForExistence(timeout: 5),
                      "The roster's only row did not open its creature's entry")

        let share = app.buttons[AccessibilityID.GalleryEntry.share]
        XCTAssertTrue(share.waitForExistence(timeout: 5), "Share button missing from the entry detail")
        XCTAssertTrue(share.isHittable, "Share button is not reachable")

        tapBackButton()
        XCTAssertTrue(detail.waitForNonExistence(timeout: 5), "Back did not pop the entry detail")
        tapBackButton()
        XCTAssertTrue(gallery.waitForExistence(timeout: 5), "Back did not return to the grid")
    }

    /// A species with several creatures opens the roster first, and a row from there opens the
    /// entry - the same two hops as the single-creature case above, with a choice to make on the
    /// first one.
    ///
    /// Premium, so every row is live and the two-hop path is what's under test. On the free tier
    /// the cap keeps the newest three creatures the user can open - the betta, and two of these
    /// five goldfish - so the roster would come up part-veiled and this would be testing the cap
    /// as much as the navigation. That path has its own case below.
    func testMultipleCreaturesOpenRosterThenEntry() {
        let gallery = openGallery(premium: true)

        tapCell(AccessibilityID.Gallery.cell("goldfish"))

        let roster = element(AccessibilityID.SpeciesRoster.root)
        XCTAssertTrue(roster.waitForExistence(timeout: 5),
                      "A cell holding several creatures did not open the species roster")
        XCTAssertTrue(elements(AccessibilityID.SpeciesRoster.row).firstMatch.waitForExistence(timeout: 5),
                      "The roster rendered no rows")

        tapAny(AccessibilityID.SpeciesRoster.row)
        XCTAssertTrue(element(AccessibilityID.GalleryEntry.root).waitForExistence(timeout: 5),
                      "A roster row did not open its creature's entry")

        tapBackButton()
        tapBackButton()
        XCTAssertTrue(gallery.waitForExistence(timeout: 5), "Back did not walk out to the grid")
    }

    /// Free tier: a roster row past the 3-creature cap is dimmed rather than hidden - it is still
    /// a creature the user raised and named - and tapping it opens the paywall instead of the
    /// entry.
    ///
    /// The goldfish roster is deliberately **mixed**, and asserting the split is the point. The
    /// cap's three kept slots go to the newest creatures a free user can actually open - on this
    /// seed Cinder the betta (6 days back) and the goldfish Nugget (8) and Marigold (16) - so two
    /// goldfish rows stay live and the four older ones (25, 35, 120 and 263 days) are veiled. The
    /// 120 is Copper, the canonical raising the seed carries so the roster shows what the five
    /// morphs are a departure from; it is why this count is four rather than the three it was. Until
    /// the cap was fixed to choose the kept set from reachable records only, the slots went to the
    /// three newest records outright - the sea pig, the blobfish and the reef shark, every one of
    /// them in a premium biome the user could not open anyway - and the whole reachable roster
    /// came out veiled. Asserting 2 live rows rather than the "every goldfish is capped" the old
    /// positional rule produced is what keeps that from coming back.
    func testCappedRosterRowOpensPaywall() {
        openGallery()   // default launch is free tier

        tapCell(AccessibilityID.Gallery.cell("goldfish"))
        XCTAssertTrue(element(AccessibilityID.SpeciesRoster.root).waitForExistence(timeout: 5),
                      "The goldfish cell did not open the species roster")

        let locked = elements(AccessibilityID.SpeciesRoster.lockedRow)
        XCTAssertTrue(locked.firstMatch.waitForExistence(timeout: 5),
                      "A free user past the cap should have locked roster rows")
        assertCount(locked, equals: 4)
        assertCount(elements(AccessibilityID.SpeciesRoster.row), equals: 2)

        tapAny(AccessibilityID.SpeciesRoster.lockedRow)
        XCTAssertTrue(element(AccessibilityID.Paywall.root).waitForExistence(timeout: 5),
                      "Tapping a capped roster row did not present the paywall")
    }

    /// Buying from a capped row releases that row, on the screen the user is
    /// still looking at.
    ///
    /// The regression this exists for: the roster's locked set is a snapshot
    /// taken when the screen was pushed, and nothing pushed a fresh one down
    /// after a purchase - so the paywall closed, the grid underneath unlocked
    /// off the shared entitlement, and the six goldfish rows the user had just
    /// paid to keep stayed veiled behind "Subscribe to keep".
    ///
    /// It has to buy from the *roster* rather than from the grid's cap banner:
    /// the banner's paywall closes onto the grid, which was never stale, so that
    /// path passes either way.
    func testPurchasingFromACappedRowUnlocksTheRosterInPlace() {
        openGallery()   // default launch is free tier

        tapCell(AccessibilityID.Gallery.cell("goldfish"))
        XCTAssertTrue(element(AccessibilityID.SpeciesRoster.root).waitForExistence(timeout: 5),
                      "The goldfish cell did not open the species roster")
        assertCount(elements(AccessibilityID.SpeciesRoster.lockedRow), equals: 4)

        tapAny(AccessibilityID.SpeciesRoster.lockedRow)
        XCTAssertTrue(element(AccessibilityID.Paywall.root).waitForExistence(timeout: 5),
                      "Tapping a capped roster row did not present the paywall")

        tapButton(AccessibilityID.Paywall.subscribe)

        // The free-tier mock sleeps a second inside `purchase` before publishing
        // the entitlement, so this waits well past that rather than the default.
        XCTAssertTrue(element(AccessibilityID.SpeciesRoster.root).waitForExistence(timeout: 10),
                      "The paywall did not dismiss back onto the roster after a successful purchase")
        assertCount(elements(AccessibilityID.SpeciesRoster.lockedRow), equals: 0, timeout: 10)
        assertCount(elements(AccessibilityID.SpeciesRoster.row), equals: 6, timeout: 10)
    }

    /// An un-raised species opens its page rather than a dead cell - the screen that has to make
    /// the user want to go and raise it.
    func testUnraisedCellOpensSpeciesDetail() {
        openGallery(emptyGallery: true)

        tapCell(AccessibilityID.Gallery.cell("goldfish"))

        XCTAssertTrue(element(AccessibilityID.Encyclopedia.speciesDetail).waitForExistence(timeout: 5),
                      "An un-raised cell did not open the species page")
        XCTAssertTrue(app.buttons[AccessibilityID.Encyclopedia.raiseNext].waitForExistence(timeout: 5),
                      "The species page is missing its raise-next CTA between tanks")
    }

    /// The whole point of the un-raised cell: it hands the user across to the Home tab with the
    /// new-tank flow already seeded, rather than leaving them to find the species again by hand.
    func testRaiseNextJumpsToASeededNewTankFlow() {
        // `uiTestRun` wipes every persisted slice, so there is no tank in flight and the CTA is
        // live - which is the only state it fires in.
        openGallery(premium: true, emptyGallery: true)

        tapCell(AccessibilityID.Gallery.cell("octopus"))
        XCTAssertTrue(element(AccessibilityID.Encyclopedia.speciesDetail).waitForExistence(timeout: 5),
                      "An un-raised cell did not open the species page")

        tapButton(AccessibilityID.Encyclopedia.raiseNext)

        // Landed on the Home tab's theme step, opened on the octopus's own biome rather than the
        // top of the theme list.
        XCTAssertTrue(app.buttons[AccessibilityID.CreateTank.themeContinue].waitForExistence(timeout: 5),
                      "Raise-next did not open the new-tank flow on the Home tab")
        let reef = element(AccessibilityID.CreateTank.theme(.tropicalReef))
        XCTAssertTrue(reef.waitForExistence(timeout: 5), "The seeded theme step is missing the reef card")
        XCTAssertTrue(reef.isSelected, "The flow did not open on the species' own biome")
    }

    /// The detail's growth-stage scrubber moves through the species's lifecycle. The screen opens
    /// on the mature (last) stage; dragging to the first updates the caption.
    ///
    /// Guppy because its four-stage ladder is the shortest in the catalog, so the scrubber has
    /// the fewest positions to travel; premium because the whole guppy roster now sits past the
    /// free cap. It stopped being a single-record cell when the species went to five colour
    /// morphs, which costs this test nothing - the entry is two hops in whatever the count, and
    /// the row this taps is simply the newest of the three.
    func testStageSliderScrubsStages() {
        openGallery(premium: true)
        tapCell(AccessibilityID.Gallery.cell("guppy"))

        XCTAssertTrue(element(AccessibilityID.SpeciesRoster.root).waitForExistence(timeout: 5),
                      "The guppy cell did not open the species roster")
        tapAny(AccessibilityID.SpeciesRoster.row)

        XCTAssertTrue(element(AccessibilityID.GalleryEntry.root).waitForExistence(timeout: 5),
                      "Creature detail did not open")

        let caption = element(AccessibilityID.GalleryEntry.stageCaption)
        XCTAssertTrue(caption.waitForExistence(timeout: 5), "Stage caption missing")
        let matureCaption = caption.label

        let slider = app.sliders[AccessibilityID.GalleryEntry.stageSlider]
        XCTAssertTrue(slider.waitForExistence(timeout: 5), "Stage slider missing")
        slider.adjust(toNormalizedSliderPosition: 0)

        assertLabelChanges(caption, from: matureCaption)
    }

    /// Free tier: a premium biome's cells are visible but gated - seeing the paid roster is the
    /// pitch, and tapping one opens the paywall rather than a species screen.
    func testLockedBiomeCellOpensPaywall() {
        let gallery = openGallery()   // default launch is free tier

        XCTAssertTrue(element(AccessibilityID.Gallery.cell("goldfish")).waitForExistence(timeout: 5),
                      "Freshwater should stay reachable on the free tier")

        tapCell(AccessibilityID.Gallery.lockedCell("octopus"))

        let paywall = element(AccessibilityID.Paywall.root)
        XCTAssertTrue(paywall.waitForExistence(timeout: 5),
                      "Tapping a locked biome's cell did not present the paywall")

        tapButton(AccessibilityID.Paywall.close)
        XCTAssertTrue(paywall.waitForNonExistence(timeout: 5), "Closing did not dismiss the paywall")
        XCTAssertTrue(gallery.waitForExistence(timeout: 5), "Gallery not visible after closing the paywall")
    }

    /// The free-tier creature cap now surfaces on the header rather than on a cell - a collected
    /// species must never visibly un-collect itself.
    func testCapBannerOpensPaywall() {
        openGallery()   // the dev seed is well past the 3-creature cap

        tapAny(AccessibilityID.Gallery.capBanner)

        XCTAssertTrue(element(AccessibilityID.Paywall.root).waitForExistence(timeout: 5),
                      "The cap banner did not present the paywall")
    }

    /// Buying from a locked biome cell unlocks the grid in place. `testPremiumUnlocksEveryBiome`
    /// below *launches* premium, which never exercises an entitlement arriving mid-session.
    func testPurchasingFromALockedBiomeCellUnlocksTheGrid() {
        let gallery = openGallery()   // default launch is free tier

        // Swiped to before anything asks whether it exists, for the reason on `tapCell`: the reef
        // section sits under Freshwater's and Amazon's, so on a phone the octopus is past the first
        // screen of a lazy grid and not in the accessibility tree until the grid scrolls near it.
        let locked = element(AccessibilityID.Gallery.lockedCell("octopus"))
        scrollIntoView(locked)
        XCTAssertTrue(locked.waitForExistence(timeout: 5), "Free tier should have a locked reef cell")
        locked.tap()
        XCTAssertTrue(element(AccessibilityID.Paywall.root).waitForExistence(timeout: 5),
                      "Tapping a locked biome's cell did not present the paywall")

        tapButton(AccessibilityID.Paywall.subscribe)

        XCTAssertTrue(gallery.waitForExistence(timeout: 10),
                      "A successful purchase did not dismiss back onto the gallery")
        XCTAssertTrue(locked.waitForNonExistence(timeout: 10),
                      "The cell that opened the paywall is still locked after buying")
        XCTAssertTrue(element(AccessibilityID.Gallery.cell("octopus")).waitForExistence(timeout: 10),
                      "The octopus should route like any other cell once the purchase lands")
    }

    /// Buying from the cap banner clears the banner and releases every veiled row behind it.
    func testPurchasingFromTheCapBannerClearsIt() {
        openGallery()   // the dev seed is well past the 3-creature cap

        let banner = element(AccessibilityID.Gallery.capBanner)
        XCTAssertTrue(banner.waitForExistence(timeout: 5), "The dev seed should be past the cap")
        tapAny(AccessibilityID.Gallery.capBanner)
        XCTAssertTrue(element(AccessibilityID.Paywall.root).waitForExistence(timeout: 5),
                      "The cap banner did not present the paywall")

        tapButton(AccessibilityID.Paywall.subscribe)

        XCTAssertTrue(banner.waitForNonExistence(timeout: 10),
                      "The cap banner survived the purchase that was meant to lift the cap")

        // And the rows it was speaking for: the roster is the screen the cap actually veils.
        tapCell(AccessibilityID.Gallery.cell("goldfish"))
        XCTAssertTrue(element(AccessibilityID.SpeciesRoster.root).waitForExistence(timeout: 5),
                      "The goldfish cell did not open the species roster")
        assertCount(elements(AccessibilityID.SpeciesRoster.lockedRow), equals: 0, timeout: 10)
    }

    /// Premium unlocks every biome: nothing is locked, the cap banner is gone, and a premium
    /// species' cell routes like any other.
    func testPremiumUnlocksEveryBiome() {
        openGallery(premium: true)

        let octopus = element(AccessibilityID.Gallery.cell("octopus"))
        // Assert the grid rendered *before* asserting "nothing is locked", so a zero count can't
        // pass simply because the screen hadn't drawn yet.
        scrollIntoView(octopus)
        XCTAssertTrue(octopus.waitForExistence(timeout: 5), "Premium gallery is missing the octopus cell")
        assertCount(elements(AccessibilityID.Gallery.lockedCell("octopus")), equals: 0)
        assertCount(elements(AccessibilityID.Gallery.capBanner), equals: 0)

        octopus.tap()
        // "Like any other" is the whole claim, and every collected cell opens its roster - the
        // octopus is one of the three species the seed raises exactly once, so this is also the
        // single-record path arriving from a premium biome.
        XCTAssertTrue(element(AccessibilityID.SpeciesRoster.root).waitForExistence(timeout: 5),
                      "A premium biome's collected cell did not open its roster")
    }

    /// The toolbar's encyclopedia button pushes the species reference; back returns.
    func testBrowseAllSpeciesOpensEncyclopedia() {
        let gallery = openGallery()

        tapButton(AccessibilityID.Gallery.browseAllSpecies)
        let encyclopedia = element(AccessibilityID.Encyclopedia.root)
        XCTAssertTrue(encyclopedia.waitForExistence(timeout: 5),
                      "Browse all species did not push the encyclopedia")

        tapBackButton()
        XCTAssertTrue(encyclopedia.waitForNonExistence(timeout: 5), "Back did not pop the encyclopedia")
        XCTAssertTrue(gallery.waitForExistence(timeout: 5), "Back did not return to the gallery")
    }

    /// With nothing raised the header's first-run line shows - but the grid still draws every
    /// slot, which is the difference between an empty state and an empty screen.
    func testEmptyGalleryKeepsEverySlot() {
        openGallery(emptyGallery: true)

        XCTAssertTrue(element(AccessibilityID.Gallery.emptyState).waitForExistence(timeout: 5),
                      "Empty gallery did not show its first-run line")
        XCTAssertTrue(element(AccessibilityID.Gallery.cell("goldfish")).waitForExistence(timeout: 5),
                      "The grid should still draw every species slot with nothing raised")
        XCTAssertTrue(app.buttons[AccessibilityID.Gallery.browseAllSpecies].waitForExistence(timeout: 5),
                      "The encyclopedia button should stay in the toolbar with nothing raised")
    }

    // MARK: - Helpers

    /// Taps a grid cell by id, scrolling it into view **first**.
    ///
    /// The sections are `LazyVGrid`s, so a cell below the fold is not merely off screen - it has
    /// never been instantiated, and is absent from the accessibility tree entirely. `tapAny` waits
    /// for existence *before* it scrolls, so it fails outright on anything past the first screen
    /// (the reef's octopus onwards). `scrollIntoView` swipes while `isHittable` is false, which
    /// covers "not built yet" as well as "built but off screen" - so it has to run first, and the
    /// existence check becomes the assertion that the swiping actually found the cell.
    ///
    /// Scoped to this suite rather than folded into `tapAny`: the Gallery is the one screen the
    /// runtime-memory rules require to be lazy, and reordering the shared helper would make every
    /// other suite swipe at a sheet that is merely still presenting.
    private func tapCell(_ id: String, timeout: TimeInterval = 5,
                         file: StaticString = #filePath, line: UInt = #line) {
        let cell = element(id)
        scrollIntoView(cell)
        XCTAssertTrue(cell.waitForExistence(timeout: timeout),
                      "\(id) not found in the grid", file: file, line: line)
        cell.tap()
    }

    /// Launches past onboarding, switches to the Gallery tab, and asserts the grid root appeared.
    @discardableResult
    private func openGallery(premium: Bool = false, emptyGallery: Bool = false,
                             file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        launch(onboardingSeen: true, premium: premium, emptyGallery: emptyGallery)
        // "Gallery" is the en-US tab title - the label fallback for when the tab-item id doesn't
        // surface on the tab-bar button.
        openTab(AccessibilityID.Tab.gallery, label: "Gallery", fallbackIndex: 1, file: file, line: line)
        let gallery = element(AccessibilityID.Gallery.root)
        XCTAssertTrue(gallery.waitForExistence(timeout: 5), "Gallery tab did not appear", file: file, line: line)
        return gallery
    }
}
