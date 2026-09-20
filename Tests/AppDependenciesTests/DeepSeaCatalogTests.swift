import Models
import Testing

@testable import AppDependencies

/// Bundled-catalog guards for the Deep Sea theme.
///
/// The catalogs are pure data, so the failure mode they have is not a crash -
/// it is shipping something subtly wrong that nothing notices. These tests pin
/// the parts that are (a) load-bearing for rendering, (b) frozen forever once
/// released, or (c) easy to break while editing a neighbouring entry.
struct DeepSeaCatalogTests {

    private let species = BundledSpeciesRepository()
    private let journeys = BundledJourneyRepository()

    // MARK: - Species roster

    /// The roster is exactly seven, and the ids are frozen. Every id doubles as
    /// the sprite-asset prefix, the localization-key segment and an analytics
    /// value, so a rename after release breaks archived tanks' art and splits
    /// funnel queries in two.
    @Test("Deep Sea ships exactly the seven expected species ids")
    func rosterIsTheSevenFrozenIDs() {
        let ids = species.species(in: .deepSea).map(\.id).sorted()
        #expect(ids == [
            "anglerfish",
            "blobfish",
            "giant-squid",
            "gulper-eel",
            "jellyfish",
            "sea-pig",
            "viperfish",
        ])
    }

    /// Stage counts drive the steps bar's growth-segment count (`stageCount - 1`), and
    /// each is a biological claim rather than a tuning knob. Pin them so a
    /// "let's make these consistent" edit has to argue with the biology first.
    @Test("each Deep Sea species keeps its biologically-grounded stage count")
    func stageCountsMatchBiology() {
        let expected: [String: Int] = [
            "gulper-eel": 3,   // leptocephalus → juvenile → adult, nothing else observed
            "blobfish": 4,     // coarse on purpose - post-hatch development is undocumented
            "giant-squid": 4,  // rarely seen alive, so no finer breakdown is honest
            "anglerfish": 5,   // distinct planktonic larva
            "viperfish": 5,    // distinct planktonic larva
            "sea-pig": 5,      // the textbook holothurian larval series
            "jellyfish": 6,    // polyp → strobila → ephyra → three medusa phases
        ]
        for (id, count) in expected {
            let match = species.species(id: id)
            #expect(match?.stageCount == count, "\(id) should have \(count) stages")
        }
    }

    /// The sea pig's three larval names are the textbook echinoderm sequence and
    /// each one is a different animal to draw: a transparent bilateral feeder,
    /// then a ciliated barrel, then the settling form that puts out its first
    /// five tentacles. Collapsing any of them into a generic `larva` throws away
    /// the most dramatic ladder in the catalog.
    @Test("the sea pig keeps all three holothurian larval phases, in order")
    func seaPigKeepsEveryLarvalPhase() throws {
        let seaPig = try #require(species.species(id: "sea-pig"))
        // Hoisted out of `#expect`: `map` is `rethrows`, and handing it a key
        // path inside the macro's expansion trips "call is to 'rethrows'
        // function, but argument function can throw".
        let stages = seaPig.growthStages.map(\.id)
        #expect(stages == ["auricularia", "doliolaria", "pentactula", "juvenile", "adult"])
    }

    /// The blobfish deliberately does *not* use `larvalFishStages`. Reaching
    /// five by adding a speculative `larva` would invent biology nobody has
    /// observed at 1,000 m, and would make it the third species in this one
    /// theme rendering the identical ladder - the opposite of what a new
    /// species is for.
    @Test("the blobfish keeps its own four-stage ladder, not the larval-fish one")
    func blobfishDoesNotReuseTheLarvalFishLadder() throws {
        let blobfish = try #require(species.species(id: "blobfish"))
        let stages = blobfish.growthStages.map(\.id)
        #expect(stages == ["hatchling", "juvenile", "sub-adult", "adult"])

        let anglerfish = try #require(species.species(id: "anglerfish"))
        #expect(blobfish.growthStages != anglerfish.growthStages)
    }

    /// Deep Sea's two later additions were picked to stay *off* seven stages.
    /// `TropicalReefCatalogTests` asserts the reef is the only theme handing a
    /// player every bar density the app ships, which is the reef's own
    /// differentiator on the theme that fronts the paywall. Adding a 7-stage
    /// species here would silently take that claim away, so the constraint is
    /// written down on this side too rather than only failing over there.
    @Test("Deep Sea deliberately leaves the every-density claim to the reef")
    func deepSeaDoesNotCoverEveryDensity() {
        let densities = Set(species.species(in: .deepSea).map(\.stageCount))
        #expect(!densities.contains(7))
        #expect(densities != [3, 4, 5, 6, 7])
    }

    /// The theme's terminal stages are `adult`, not the generic fish series'
    /// `mature`: the last transition changes the body plan rather than growing
    /// the same animal to breeding size. The two later additions follow their
    /// neighbours rather than the default.
    @Test("the short-laddered Deep Sea species all terminate on adult")
    func shortLaddersTerminateOnAdult() {
        for id in ["gulper-eel", "giant-squid", "sea-pig", "blobfish"] {
            #expect(species.species(id: id)?.growthStages.last?.id == "adult",
                    "\(id) should end on adult")
        }
    }

    // MARK: - Journeys

    /// Adding species to a theme must not disturb its scenes: the journey ids
    /// are referenced by every tank and archived record made under them, so the
    /// registry is permanent.
    @Test("Deep Sea still ships exactly its three frozen journey ids")
    func journeyRosterIsUnchanged() {
        let ids = journeys.journeys(in: .deepSea).map(\.id).sorted()
        #expect(ids == ["bioluminescent-drift", "deep-sea-descent", "marine-snow"])
        #expect(journeys.defaultJourney(for: .deepSea).id == "deep-sea-descent")
    }
}
