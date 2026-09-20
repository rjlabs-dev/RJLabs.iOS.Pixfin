import Models
import SharedUI
import Testing

@testable import AppDependencies

/// Bundled-catalog guards for the Tropical Reef theme.
///
/// Same purpose as the Satoyama and Amazon guards: the catalog is pure data, so
/// its failure mode is not a crash but shipping something subtly wrong that
/// nothing notices. These pin the parts that are frozen forever once released,
/// are load-bearing for rendering, or are easy to undo while editing a
/// neighbour.
///
/// The cross-catalog invariants that span every theme (a default journey per
/// theme, globally-unique ids, catalog totals) live once in
/// `SatoyamaCatalogTests` rather than being copied per theme.
struct TropicalReefCatalogTests {

    private let species = BundledSpeciesRepository()

    // MARK: - Roster

    /// Seven, and the ids are frozen. Every id doubles as the sprite-asset
    /// prefix, the localization-key segment and an analytics value, so a rename
    /// after release breaks archived tanks' art and splits funnel queries in two.
    ///
    /// `blacktip-reef-shark` carries `reef` on purpose: *Carcharhinus
    /// melanopterus* and *C. limbatus* are different animals whose common names
    /// have nearly converged, and shortening the id would quietly claim the
    /// wrong one.
    @Test("Tropical Reef ships exactly the seven expected species ids")
    func rosterIsTheSevenFrozenIDs() {
        let ids = species.species(in: .tropicalReef).map(\.id).sorted()
        #expect(ids == [
            "blacktip-reef-shark",
            "blue-tang",
            "clownfish",
            "mantis-shrimp",
            "octopus",
            "seahorse",
            "snowflake-moray",
        ])
    }

    // MARK: - Stage ladders

    /// Stage counts drive the steps bar's growth-segment count (`stageCount - 1`), and
    /// each is a biological claim rather than a tuning knob. Pin them so a
    /// "let's make these consistent" edit has to argue with the biology first.
    @Test("each Tropical Reef species keeps its biologically-grounded stage count")
    func stageCountsMatchBiology() {
        let expected: [String: Int] = [
            "octopus": 3,              // semelparous — no distinct post-adult phase
            "blacktip-reef-shark": 4,  // live-bearer — no egg, no larva
            "clownfish": 5,
            "blue-tang": 5,
            "seahorse": 5,
            "mantis-shrimp": 6,        // two distinct planktonic larval phases
            "snowflake-moray": 7,
        ]
        for (id, count) in expected {
            let match = species.species(id: id)
            #expect(match?.stageCount == count, "\(id) should have \(count) stages")
        }
    }

    /// The design claim the two later additions were picked to satisfy: the reef
    /// is the only theme that hands a player every bar density the app ships.
    /// A stage-count edit anywhere in this roster silently costs that, so it is
    /// asserted rather than left in a comment.
    @Test("Tropical Reef covers every stage density in the app, 3 through 7")
    func reefCoversEveryDensity() {
        let reef = Set(species.species(in: .tropicalReef).map(\.stageCount))
        #expect(reef == [3, 4, 5, 6, 7])

        for theme in SpeciesTheme.allCases where theme != .tropicalReef {
            let other = Set(species.species(in: theme).map(\.stageCount))
            #expect(other != [3, 4, 5, 6, 7],
                    "\(theme) also covers every density; the reef's claim is no longer unique")
        }
    }

    /// The mantis shrimp's first two stages are the textbook larval pair for a
    /// gonodactyloid stomatopod, in that order, and they are the whole reason
    /// the ladder is six rather than five. Collapsing either into a generic
    /// `larva` throws away the only part of the ladder worth reading.
    @Test("the mantis shrimp keeps both stomatopod larval phases, in order")
    func mantisShrimpKeepsBothLarvalPhases() throws {
        let shrimp = try #require(species.species(id: "mantis-shrimp"))
        #expect(shrimp.scientificName == "Odontodactylus scyllarus")
        #expect(shrimp.growthStages.map(\.id) == [
            "pseudozoea", "erichthus", "post-larva", "juvenile", "sub-adult", "adult",
        ])
    }

    /// The one place in the catalog where a stage's id and its localization key
    /// deliberately diverge. `GrowthStage.Pup` is the river stingray's, and
    /// several languages name the animal there rather than reaching for a
    /// generic word for a live-born young — German *Jungrochen*, Japanese
    /// 稚エイ, Chinese 幼鳐 all say *young ray*. Pointing a shark at that key
    /// misnames it in four of the nine catalogs, and it does so invisibly to
    /// anyone reading only English.
    @Test("the shark's pup uses its own localization key, not the ray's")
    func sharkPupDoesNotBorrowTheRaysKey() throws {
        let shark = try #require(species.species(id: "blacktip-reef-shark"))
        let pup = try #require(shark.growthStages.first)

        #expect(pup.id == "pup")
        #expect(pup.nameKey == "GrowthStage.SharkPup")
        #expect(pup.nameKey != "GrowthStage.Pup")

        // The ray keeps the key the shark declined, so this is a divergence
        // rather than a rename that left the ray behind.
        let ray = try #require(species.species(id: "river-stingray"))
        #expect(ray.growthStages.first?.nameKey == "GrowthStage.Pup")
    }

    /// Both later additions terminate on `adult` rather than `mature`, on the
    /// Amazon precedent: *mature* says "grown to breeding size and still the
    /// same animal", which undersells a last transition that finishes the
    /// mantis shrimp's club or the shark's fins. Don't normalise them.
    @Test("the reef's two later additions terminate on adult, not mature")
    func adultTerminatedLaddersStayAdult() {
        for id in ["mantis-shrimp", "blacktip-reef-shark"] {
            #expect(species.species(id: id)?.growthStages.last?.id == "adult", "\(id)")
        }
    }

    // MARK: - Rendering

    /// The reef is four fish plus three animals that are not fish, and the grid
    /// should read that way while the art is outstanding. `ant.fill` follows the
    /// freshwater crab — an arthropod glyph for an arthropod — and the shark
    /// takes `fish.fill` honestly rather than as the compromise the river
    /// dolphin makes with the same glyph.
    @Test("the invertebrates carry silhouette-appropriate placeholders")
    func placeholdersBreakUpTheFishGrid() {
        #expect(species.species(id: "octopus")?.symbolPlaceholder == "circle.hexagongrid.fill")
        #expect(species.species(id: "mantis-shrimp")?.symbolPlaceholder == "ant.fill")
        #expect(species.species(id: "blacktip-reef-shark")?.symbolPlaceholder == "fish.fill")
    }

    /// Every stage id must resolve to a `GrowthStage.<Name>` localization key. A
    /// stage carrying an empty or malformed key renders as a raw key string in
    /// the day-counter line, which is the kind of thing that ships unnoticed.
    @Test("every Tropical Reef growth stage declares a GrowthStage localization key")
    func everyStageHasANameKey() {
        for creature in species.species(in: .tropicalReef) {
            for stage in creature.growthStages {
                #expect(
                    stage.nameKey.hasPrefix("GrowthStage."),
                    "\(creature.id)/\(stage.id) has nameKey \(stage.nameKey)"
                )
                #expect(!stage.id.isEmpty)
            }
        }
    }

    /// Two species, two statuses, and the contrast between them is the point:
    /// this is the encyclopedia's conservation line rather than decoration.
    /// The blacktip reef shark is the only Vulnerable species the reef holds,
    /// off a real 2020 IUCN assessment rather than a guess.
    ///
    /// The mantis shrimp is Not Evaluated, which is a different claim from
    /// Data Deficient rather than a softer version of it: DD means assessed
    /// and inconclusive, NE means never assessed at all, and no IUCN
    /// assessment of Odontodactylus scyllarus exists. It read Data Deficient
    /// until `notEvaluated` was added to the enum, because DD had been the
    /// catch-all for both meanings. Do not normalise it back - Data Deficient
    /// here asserts an assessment that was never made.
    @Test("the shark and the mantis shrimp carry their real conservation statuses")
    func conservationStatusesAreReal() {
        #expect(species.species(id: "blacktip-reef-shark")?.conservationStatus == .vulnerable)
        #expect(species.species(id: "mantis-shrimp")?.conservationStatus == .notEvaluated)
    }
}
