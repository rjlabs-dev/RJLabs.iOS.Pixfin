import Foundation
import Testing

@testable import Models

/// `SpeciesTheme` is persisted by raw value inside every `Tank` and
/// `GalleryRecord`, and its `analyticsName` is a funnel dimension. Both are
/// frozen once shipped, so these are the guards that make a rename fail loudly
/// instead of silently orphaning archived tanks or splitting a query in two.
struct SpeciesThemeTests {

    @Test("raw values are frozen - archived tanks decode by these exact strings")
    func rawValuesAreFrozen() {
        #expect(SpeciesTheme.freshwater.rawValue == "freshwater")
        #expect(SpeciesTheme.tropicalReef.rawValue == "tropicalReef")
        #expect(SpeciesTheme.deepSea.rawValue == "deepSea")
        #expect(SpeciesTheme.satoyama.rawValue == "satoyama")
        #expect(SpeciesTheme.amazon.rawValue == "amazon")
        #expect(SpeciesTheme.allCases.count == 5)
    }

    /// The analytics dimension is kebab-case by convention (matching `Journey.id`
    /// and `Species.id`), which is why it is a separate property from the raw
    /// value rather than derived from it.
    @Test("analytics names stay kebab-case and distinct from the raw values")
    func analyticsNames() {
        #expect(SpeciesTheme.freshwater.analyticsName == "freshwater")
        #expect(SpeciesTheme.tropicalReef.analyticsName == "tropical-reef")
        #expect(SpeciesTheme.deepSea.analyticsName == "deep-sea")
        #expect(SpeciesTheme.satoyama.analyticsName == "satoyama")
        #expect(SpeciesTheme.amazon.analyticsName == "amazon")

        let names = SpeciesTheme.allCases.map(\.analyticsName)
        #expect(Set(names).count == names.count, "analytics names must be unique")
    }

    @Test("Freshwater is the only free theme")
    func onlyFreshwaterIsFree() {
        #expect(SpeciesTheme.freshwater.isPremium == false)
        for theme in SpeciesTheme.allCases where theme != .freshwater {
            #expect(theme.isPremium, "\(theme) should be premium")
        }
    }

    /// Declaration order is what four surfaces render - the theme picker, the
    /// Encyclopedia's sections, the Gallery's collection sections and the
    /// paywall's gradient strip all iterate `allCases` - and since the reorder
    /// that moved Amazon out of the last slot it is a merchandising decision
    /// rather than the order the themes shipped. Pinning it is what makes an
    /// accidental reshuffle fail, and what stops a sixth theme being appended
    /// into the slot the analytics say nobody taps without someone deciding
    /// that is where it belongs.
    ///
    /// It also protects the read the reorder exists to produce: the comparison
    /// is Amazon's tap share now against its share before, which only means
    /// anything while the order it is measured under is the order that shipped.
    @Test("display order is pinned - a merchandising decision, not shipping order")
    func displayOrderIsPinned() {
        #expect(SpeciesTheme.allCases == [
            .freshwater,     // free, and the picker's seeded default
            .amazon,         // promoted off the last slot: largest roster
            .tropicalReef,
            .satoyama,
            .deepSea,
        ])
    }

    /// Adding a case is safe in the direction that matters: every tank archived
    /// before Amazon shipped still decodes. (The reverse is not true and
    /// cannot be made true — an older build cannot decode a newer case — which
    /// is exactly why the raw value is frozen from here on.)
    @Test("themes that predate Amazon still round-trip through Codable")
    func legacyValuesStillDecode() throws {
        for raw in ["freshwater", "tropicalReef", "deepSea", "satoyama"] {
            let data = Data("\"\(raw)\"".utf8)
            let decoded = try JSONDecoder().decode(SpeciesTheme.self, from: data)
            #expect(decoded.rawValue == raw)
        }
    }

    @Test("an unknown theme raw value fails to decode rather than defaulting")
    func unknownValueFailsLoudly() {
        let data = Data("\"kelpForest\"".utf8)
        #expect(throws: (any Error).self) {
            try JSONDecoder().decode(SpeciesTheme.self, from: data)
        }
    }
}
