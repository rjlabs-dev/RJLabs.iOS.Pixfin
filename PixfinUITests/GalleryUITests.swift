import SharedUI
import XCTest

/// End-to-end tests for the **Gallery tab** — the matured-creature roster, the free-tier cap
/// overlay, the archived-creature detail push, and the "Browse all species" → encyclopedia link.
///
/// DEBUG launches always seed the gallery with the 14-creature dev roster, so the default launch
/// lands on a populated, free-tier gallery (entitlement resets to `.notSubscribed`, so the
/// 3-creature cap applies). `premium: true` lifts the cap; `emptyGallery: true` skips the seed to
/// exercise the empty-roster branch. No active tank is seeded — the Gallery reads the gallery
/// slice independently of `currentTank`, and the tab bar is present regardless.
///
/// Cells are combined accessibility elements carrying `Gallery.cell` (unlocked) or
/// `Gallery.lockedCell` (free-cap), so the suite counts them and taps them via the type-agnostic
/// `elements(_:)` / `tapAny(_:)` helpers rather than `app.cells`.
final class GalleryUITests: PixfinUITestCase {

    /// The populated gallery shows its creature roster (free tier keeps the first three
    /// interactive) — proving the tab loaded its records.
    func testGalleryShowsCreatureRoster() {
        openGallery()
        XCTAssertTrue(elements(AccessibilityID.Gallery.cell).firstMatch.waitForExistence(timeout: 5),
                      "No creature cells rendered in the seeded gallery")
    }

    /// Tapping an unlocked creature cell pushes its detail; the share action is reachable there,
    /// and the system back chevron returns to the roster.
    func testTapCreatureOpensDetailAndBack() {
        let gallery = openGallery()

        tapAny(AccessibilityID.Gallery.cell)   // first unlocked cell

        let detail = element(AccessibilityID.GalleryEntry.root)
        XCTAssertTrue(detail.waitForExistence(timeout: 5),
                      "Tapping a creature cell did not push the entry detail")

        let share = app.buttons[AccessibilityID.GalleryEntry.share]
        XCTAssertTrue(share.waitForExistence(timeout: 5), "Share button missing from the entry detail")
        XCTAssertTrue(share.isHittable, "Share button is not reachable")

        tapBackButton()
        XCTAssertTrue(detail.waitForNonExistence(timeout: 5), "Back did not pop the entry detail")
        XCTAssertTrue(gallery.waitForExistence(timeout: 5), "Back did not return to the gallery roster")
    }

    /// The detail's growth-stage scrubber moves through the species's lifecycle. The screen opens
    /// on the mature (last) stage; dragging the slider to the first stage updates the stage caption
    /// ("Mature · Stage 5 of 5" → "Hatchling · Stage 1 of 5"). Every seeded creature is multi-stage,
    /// so the scrubber is always present.
    func testStageSliderScrubsStages() {
        openGallery()
        tapAny(AccessibilityID.Gallery.cell)   // first unlocked creature

        XCTAssertTrue(element(AccessibilityID.GalleryEntry.root).waitForExistence(timeout: 5),
                      "Creature detail did not open")

        let caption = element(AccessibilityID.GalleryEntry.stageCaption)
        XCTAssertTrue(caption.waitForExistence(timeout: 5), "Stage caption missing")
        let matureCaption = caption.label

        // Opens on the mature (rightmost) stage — drag to the first stage and confirm the caption
        // tracked the move.
        let slider = app.sliders[AccessibilityID.GalleryEntry.stageSlider]
        XCTAssertTrue(slider.waitForExistence(timeout: 5), "Stage slider missing")
        slider.adjust(toNormalizedSliderPosition: 0)

        assertLabelChanges(caption, from: matureCaption)
    }

    /// Free tier: only the first three creatures are interactive; the rest carry a locked cap
    /// overlay whose tap opens the paywall (not the detail). Closing it returns to the roster.
    func testFreeCapLockedCellOpensPaywall() {
        let gallery = openGallery()   // default launch is free tier

        // Exactly the cap is unlocked; the rest are locked.
        assertCount(elements(AccessibilityID.Gallery.cell), equals: GalleryFreeCap.unlockedLimit)
        XCTAssertTrue(elements(AccessibilityID.Gallery.lockedCell).firstMatch.waitForExistence(timeout: 5),
                      "A free user past the cap should have locked cells")

        tapAny(AccessibilityID.Gallery.lockedCell)

        let paywall = element(AccessibilityID.Paywall.root)
        XCTAssertTrue(paywall.waitForExistence(timeout: 5),
                      "Tapping a locked cell did not present the paywall")

        tapButton(AccessibilityID.Paywall.close)
        XCTAssertTrue(paywall.waitForNonExistence(timeout: 5), "Closing did not dismiss the paywall")
        XCTAssertTrue(gallery.waitForExistence(timeout: 5), "Gallery not visible after closing the paywall")
    }

    /// Premium lifts the cap: no cell is locked, and a cell *past* the free limit — the 4th
    /// creature, which a free user sees locked — opens its detail instead of the paywall.
    func testPremiumHasNoLockedCellsAndCellsAreInteractive() {
        openGallery(premium: true)

        // Assert the roster loaded *before* asserting "no locked cells", so the zero count can't
        // pass simply because the screen hadn't rendered yet.
        XCTAssertTrue(elements(AccessibilityID.Gallery.cell).firstMatch.waitForExistence(timeout: 5),
                      "Premium gallery rendered no creature cells")
        assertCount(elements(AccessibilityID.Gallery.lockedCell), equals: 0)

        // Tap the first cell *past* the free cap (the 4th creature — locked for a free user).
        // Opening its detail rather than the paywall is what proves premium lifted the gate;
        // the always-unlocked first three wouldn't demonstrate that.
        let beyondCap = elements(AccessibilityID.Gallery.cell).element(boundBy: GalleryFreeCap.unlockedLimit)
        XCTAssertTrue(beyondCap.waitForExistence(timeout: 5), "Premium gallery is missing a cell past the free cap")
        scrollIntoView(beyondCap)
        beyondCap.tap()

        XCTAssertTrue(element(AccessibilityID.GalleryEntry.root).waitForExistence(timeout: 5),
                      "A premium creature cell past the free cap did not open its detail")
    }

    /// The "Browse all species" row beneath the grid pushes the encyclopedia; back returns.
    func testBrowseAllSpeciesOpensEncyclopedia() {
        let gallery = openGallery()

        tapButton(AccessibilityID.Gallery.browseAllSpecies)   // scrolls into view (below the grid)
        let encyclopedia = element(AccessibilityID.Encyclopedia.root)
        XCTAssertTrue(encyclopedia.waitForExistence(timeout: 5),
                      "Browse all species did not push the encyclopedia")

        tapBackButton()
        XCTAssertTrue(encyclopedia.waitForNonExistence(timeout: 5), "Back did not pop the encyclopedia")
        XCTAssertTrue(gallery.waitForExistence(timeout: 5), "Back did not return to the gallery")
    }

    /// With no archived creatures, the gallery shows its empty state — no cells — while the
    /// "Browse all species" row stays available.
    func testEmptyGalleryShowsEmptyState() {
        openGallery(emptyGallery: true)

        XCTAssertTrue(element(AccessibilityID.Gallery.emptyState).waitForExistence(timeout: 5),
                      "Empty gallery did not show its empty state")
        assertCount(elements(AccessibilityID.Gallery.cell), equals: 0)
        XCTAssertTrue(app.buttons[AccessibilityID.Gallery.browseAllSpecies].waitForExistence(timeout: 5),
                      "Browse all species row should remain in the empty state")
    }

    // MARK: - Helpers

    /// Launches past onboarding, switches to the Gallery tab, and asserts the roster root appeared.
    @discardableResult
    private func openGallery(premium: Bool = false, emptyGallery: Bool = false,
                             file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        launch(onboardingSeen: true, premium: premium, emptyGallery: emptyGallery)
        // "Gallery" is the en-US tab title — the label fallback for when the tab-item id doesn't
        // surface on the tab-bar button.
        openTab(AccessibilityID.Tab.gallery, label: "Gallery", file: file, line: line)
        let gallery = element(AccessibilityID.Gallery.root)
        XCTAssertTrue(gallery.waitForExistence(timeout: 5), "Gallery tab did not appear", file: file, line: line)
        return gallery
    }
}

/// The free-tier gallery cap, mirrored from `GalleryListFeature.State.freeCapLimit` (which is
/// `internal`, so the black-box UI target can't read it). Frozen by the same contract as the
/// shipped accessibility-id values — if the product cap changes, both move together.
private enum GalleryFreeCap {
    static let unlockedLimit = 3
}
