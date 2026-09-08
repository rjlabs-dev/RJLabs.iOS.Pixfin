import Models
import SharedUI
import XCTest

/// End-to-end tests for the **Encyclopedia** — the browsable species reference reached from the
/// Gallery tab's "Browse all species" row (it has no tab of its own). The catalog groups species
/// by theme; premium sections (Tropical Reef, Deep Sea) are locked on the free tier and route to
/// the paywall, while every species row pushes a detail screen onto the navigation stack.
///
/// Each test launches with `emptyGallery: true` so the "Browse all species" row sits near the top
/// of the Gallery scroll (it is a toolbar button now, not a row under the grid); the encyclopedia catalog is
/// independent of the gallery, so an empty roster doesn't affect it.
final class EncyclopediaUITests: PixfinUITestCase {

    /// The free-tier Freshwater section renders its species rows.
    func testEncyclopediaShowsFreshwaterSpecies() {
        openEncyclopedia()
        XCTAssertTrue(
            app.buttons[AccessibilityID.Encyclopedia.speciesCell(Fixtures.freshwaterSpecies)].waitForExistence(timeout: 5),
            "Freshwater species row did not render in the encyclopedia"
        )
    }

    /// Tapping a species row pushes its detail screen; the system back chevron pops it.
    func testTapSpeciesPushesDetailAndBack() {
        let encyclopedia = openEncyclopedia()

        tapButton(AccessibilityID.Encyclopedia.speciesCell(Fixtures.freshwaterSpecies))
        let detail = element(AccessibilityID.Encyclopedia.speciesDetail)
        XCTAssertTrue(detail.waitForExistence(timeout: 5), "Tapping a species did not push the detail screen")

        tapBackButton()
        XCTAssertTrue(detail.waitForNonExistence(timeout: 5), "Back did not pop the species detail")
        XCTAssertTrue(encyclopedia.waitForExistence(timeout: 5), "Back did not return to the encyclopedia")
    }

    /// Free tier: a premium section shows a locked cell that opens the paywall (its species aren't
    /// browsable until subscribed), while the free Freshwater section stays browsable. Closing the
    /// paywall returns to the catalog.
    func testFreeTierLockedSectionOpensPaywall() {
        let encyclopedia = openEncyclopedia()   // free tier

        XCTAssertTrue(
            app.buttons[AccessibilityID.Encyclopedia.speciesCell(Fixtures.freshwaterSpecies)].waitForExistence(timeout: 5),
            "Free-tier Freshwater section should still be browsable"
        )
        tapButton(AccessibilityID.Encyclopedia.lockedSection(.tropicalReef))

        let paywall = element(AccessibilityID.Paywall.root)
        XCTAssertTrue(paywall.waitForExistence(timeout: 5), "Locked section did not open the paywall")

        tapButton(AccessibilityID.Paywall.close)
        XCTAssertTrue(paywall.waitForNonExistence(timeout: 5), "Closing did not dismiss the paywall")
        XCTAssertTrue(encyclopedia.waitForExistence(timeout: 5),
                      "Did not return to the encyclopedia after closing the paywall")
    }

    /// Buying from a locked section unlocks it on the screen the user is still
    /// on. `testPremiumUnlocksPremiumSections` below *launches* premium, which
    /// proves the gate reads right but never exercises an entitlement arriving
    /// mid-session - the only way this screen can go stale.
    func testPurchasingFromALockedSectionUnlocksItInPlace() {
        let encyclopedia = openEncyclopedia()   // free tier

        let locked = app.buttons[AccessibilityID.Encyclopedia.lockedSection(.tropicalReef)]
        XCTAssertTrue(locked.waitForExistence(timeout: 5), "Free tier should have a locked reef section")
        tapButton(AccessibilityID.Encyclopedia.lockedSection(.tropicalReef))
        XCTAssertTrue(element(AccessibilityID.Paywall.root).waitForExistence(timeout: 5),
                      "Locked section did not open the paywall")

        tapButton(AccessibilityID.Paywall.subscribe)

        // The free-tier mock sleeps a second inside `purchase` before publishing
        // the entitlement, so these wait well past the default.
        XCTAssertTrue(encyclopedia.waitForExistence(timeout: 10),
                      "A successful purchase did not dismiss back onto the encyclopedia")
        XCTAssertTrue(locked.waitForNonExistence(timeout: 10),
                      "The section that opened the paywall is still locked after buying")
        XCTAssertTrue(
            app.buttons[AccessibilityID.Encyclopedia.speciesCell(Fixtures.tropicalReefSpecies)]
                .waitForExistence(timeout: 10),
            "A reef species should be browsable once the purchase lands"
        )
    }

    /// Premium unlocks every section: no locked cells, and a premium-theme species row opens its
    /// detail just like a free one.
    func testPremiumUnlocksPremiumSections() {
        openEncyclopedia(premium: true)

        // Assert the catalog loaded before asserting "no locked cells", so the absence isn't just
        // an un-rendered screen.
        XCTAssertTrue(
            app.buttons[AccessibilityID.Encyclopedia.speciesCell(Fixtures.freshwaterSpecies)].waitForExistence(timeout: 5),
            "Encyclopedia catalog did not render"
        )
        XCTAssertFalse(app.buttons[AccessibilityID.Encyclopedia.lockedSection(.tropicalReef)].exists,
                       "Premium user should see no locked Tropical Reef section")
        XCTAssertFalse(app.buttons[AccessibilityID.Encyclopedia.lockedSection(.deepSea)].exists,
                       "Premium user should see no locked Deep Sea section")

        tapButton(AccessibilityID.Encyclopedia.speciesCell(Fixtures.tropicalReefSpecies))
        XCTAssertTrue(element(AccessibilityID.Encyclopedia.speciesDetail).waitForExistence(timeout: 5),
                      "A premium-section species did not open its detail")
    }

    // MARK: - The Varieties list

    /// A variety row pushes that morph's own entry, which is the only place its
    /// provenance, its prose and its three facts can be read without owning a
    /// creature wearing it.
    ///
    /// With no tank seated the entry is in its `noTank` state, so the wear CTA is
    /// **removed** and the status line stands in its place. Asserting both is how
    /// this proves the guard is a rule rather than a style - the same thing
    /// `raiseNextBlocked` does one screen up.
    func testTapVarietyPushesMorphEntryAndBack() {
        openEncyclopedia()

        tapButton(AccessibilityID.Encyclopedia.speciesCell(Fixtures.freshwaterSpecies))
        let detail = element(AccessibilityID.Encyclopedia.speciesDetail)
        XCTAssertTrue(detail.waitForExistence(timeout: 5), "Species detail did not open")

        tapButton(AccessibilityID.Encyclopedia.varietyRow(Fixtures.freshwaterVariety))
        let morphEntry = element(AccessibilityID.Encyclopedia.morphDetail)
        XCTAssertTrue(morphEntry.waitForExistence(timeout: 5),
                      "Tapping a variety did not push the morph entry")
        XCTAssertTrue(
            element(AccessibilityID.Encyclopedia.morphWearStatus).waitForExistence(timeout: 5),
            "With no tank running the morph entry should explain why it cannot offer the colour"
        )
        XCTAssertFalse(app.buttons[AccessibilityID.Encyclopedia.morphWear].exists,
                       "The wear CTA must be removed, not merely disabled, with no tank to wear it on")

        tapBackButton()
        XCTAssertTrue(morphEntry.waitForNonExistence(timeout: 5), "Back did not pop the morph entry")
        XCTAssertTrue(detail.waitForExistence(timeout: 5), "Back did not return to the species detail")
    }

    /// The cross-tab hop: over a running tank of that species the entry offers the
    /// colour, and taking it lands on the Tank tab with the offer sheet open on
    /// the variety that was being read.
    ///
    /// The seeded tank is a betta, so this browses the betta's varieties - a
    /// goldfish morph over a betta tank is the `otherSpecies` refusal instead.
    func testMorphEntryOffersTheColourOverAMatchingTank() {
        openEncyclopedia(seedActiveTank: true)

        tapButton(AccessibilityID.Encyclopedia.speciesCell(Fixtures.seededTankSpecies))
        XCTAssertTrue(element(AccessibilityID.Encyclopedia.speciesDetail).waitForExistence(timeout: 5),
                      "Species detail did not open")

        tapButton(AccessibilityID.Encyclopedia.varietyRow(Fixtures.seededTankVariety))
        XCTAssertTrue(element(AccessibilityID.Encyclopedia.morphDetail).waitForExistence(timeout: 5),
                      "Tapping a variety did not push the morph entry")
        XCTAssertFalse(element(AccessibilityID.Encyclopedia.morphWearStatus).exists,
                       "With a matching tank running the CTA says it; the status line should be absent")

        tapButton(AccessibilityID.Encyclopedia.morphWear)
        XCTAssertTrue(element(AccessibilityID.MorphOffer.root).waitForExistence(timeout: 5),
                      "The wear CTA did not open the colour offer over the tank")
    }

    /// The refusal that is not about the tank being finished: mid-tank
    /// abandonment is forbidden, so a variety of some *other* species has nothing
    /// to be worn on either.
    func testMorphEntryRefusesAVarietyOfAnotherSpecies() {
        openEncyclopedia(seedActiveTank: true)   // a betta tank

        tapButton(AccessibilityID.Encyclopedia.speciesCell(Fixtures.freshwaterSpecies))
        tapButton(AccessibilityID.Encyclopedia.varietyRow(Fixtures.freshwaterVariety))

        XCTAssertTrue(element(AccessibilityID.Encyclopedia.morphDetail).waitForExistence(timeout: 5),
                      "Tapping a variety did not push the morph entry")
        XCTAssertTrue(element(AccessibilityID.Encyclopedia.morphWearStatus).waitForExistence(timeout: 5),
                      "A variety of another species should explain itself rather than offer the colour")
        XCTAssertFalse(app.buttons[AccessibilityID.Encyclopedia.morphWear].exists,
                       "A variety of another species must not offer the colour")
    }

    // MARK: - Helpers

    /// Launches past onboarding, opens the Gallery tab, taps "Browse all species", and asserts the
    /// encyclopedia appeared. `emptyGallery` keeps the browse row reachable without scrolling past
    /// the seeded roster.
    @discardableResult
    private func openEncyclopedia(premium: Bool = false,
                                  seedActiveTank: Bool = false,
                                  file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        launch(onboardingSeen: true, premium: premium,
               seedActiveTank: seedActiveTank, emptyGallery: true)
        openTab(AccessibilityID.Tab.gallery, label: "Gallery", file: file, line: line)
        tapButton(AccessibilityID.Gallery.browseAllSpecies, file: file, line: line)
        let encyclopedia = element(AccessibilityID.Encyclopedia.root)
        XCTAssertTrue(encyclopedia.waitForExistence(timeout: 5), "Encyclopedia did not open", file: file, line: line)
        return encyclopedia
    }
}

/// Frozen `Species.id` fixtures (kebab-case, permanent post-ship like analytics ids). One per
/// gating tier so the suite can drive a free row and a premium row. Named `Fixtures`, not
/// `Species`, to avoid shadowing `Models.Species`.
private enum Fixtures {
    /// A Freshwater (free-tier) species.
    static let freshwaterSpecies = "goldfish"
    /// A Tropical Reef (premium) species.
    static let tropicalReefSpecies = "clownfish"
    /// A colour morph of `freshwaterSpecies`. Frozen post-ship like the species
    /// ids, for the same two reasons: it is the sprite-asset infix and the
    /// segment in `Morph.<id>.Name`.
    static let freshwaterVariety = "shubunkin"
    /// The species `seedActiveTank` seats, and one of its morphs - the pair the
    /// wear CTA is live for.
    static let seededTankSpecies = "betta"
    static let seededTankVariety = "marble"
}
