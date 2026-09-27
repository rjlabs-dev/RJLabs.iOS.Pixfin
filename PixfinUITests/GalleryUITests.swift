import Models
import SharedUI
import XCTest

/// End-to-end tests for the **Gallery tab** - the species collection grid, the destinations a
/// cell can route to, and the "Browse all species" link.
///
/// **A cell is a species, not a creature.** The grid draws all 32 catalog species from the first
/// launch, so "no cells" is never a valid state and positional selection is meaningless - cells
/// are addressed by `Species.id` (`Gallery.cell(_:)`).
///
/// DEBUG launches seed every catalog species, several of them more than once, so the default
/// launch lands on a populated gallery. Nothing on it is locked - no biome, no creature - for
/// anybody who can open the tab. `emptyGallery: true` leaves every cell un-raised.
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
    func testSingleCreatureCellOpensRosterThenEntry() {
        let gallery = openGallery()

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
    func testMultipleCreaturesOpenRosterThenEntry() {
        let gallery = openGallery()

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
        openGallery(emptyGallery: true)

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
    /// the fewest positions to travel. It stopped being a single-record cell when the species went
    /// to five colour morphs, which costs this test nothing - the entry is two hops in whatever the
    /// count, and the row this taps is simply the newest of the three.
    func testStageSliderScrubsStages() {
        openGallery()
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

    // The free-tier cases are gone: a locked biome cell, the cap banner, and the
    // veiled rows behind it. Nothing on this screen is locked for anybody - the
    // hard paywall is the only paywall - so there is no lock left to look for.

    /// A biome that used to be paid for routes like any other: the octopus cell opens its roster.
    func testTropicalReefCellOpensItsRoster() {
        openGallery()

        let octopus = element(AccessibilityID.Gallery.cell("octopus"))
        scrollIntoView(octopus)
        XCTAssertTrue(octopus.waitForExistence(timeout: 5), "The gallery is missing the octopus cell")

        octopus.tap()
        // Every collected cell opens its roster - the octopus is one of the three species the
        // seed raises exactly once, so this is also the single-record path from the reef.
        XCTAssertTrue(element(AccessibilityID.SpeciesRoster.root).waitForExistence(timeout: 5),
                      "A Tropical Reef cell did not open its roster")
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
    private func openGallery(emptyGallery: Bool = false,
                             file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        // No `premium` parameter any more: `launch` defaults to a subscription,
        // because the app is premium-only and a test about the gallery has to get
        // past the gate to reach it.
        launch(onboardingSeen: true, emptyGallery: emptyGallery)
        // "Gallery" is the en-US tab title - the label fallback for when the tab-item id doesn't
        // surface on the tab-bar button.
        openTab(AccessibilityID.Tab.gallery, label: "Gallery", fallbackIndex: 2, file: file, line: line)
        let gallery = element(AccessibilityID.Gallery.root)
        XCTAssertTrue(gallery.waitForExistence(timeout: 5), "Gallery tab did not appear", file: file, line: line)
        return gallery
    }
}
