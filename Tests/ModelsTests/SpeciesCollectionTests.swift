import Foundation
import Testing

@testable import Models

/// Covers `SpeciesCollection.make(catalog:records:)` - the join behind the
/// Gallery grid. The catalog decides the cells; the roster decides which of
/// them are filled. Uses a small hand-built catalog rather than the bundled one
/// so the expected counts stay readable and don't move when a species ships.
struct SpeciesCollectionTests {

    // MARK: Fixtures

    private static func species(_ id: String, _ theme: SpeciesTheme) -> Species {
        Species(
            id: id,
            theme: theme,
            scientificName: "Testus \(id)",
            conservationStatus: .leastConcern,
            growthStages: [GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling")],
            symbolPlaceholder: "fish"
        )
    }

    /// Two free species, three premium ones across two premium biomes.
    private static let catalog: [Species] = [
        species("goldfish", .freshwater),
        species("betta", .freshwater),
        species("clownfish", .tropicalReef),
        species("octopus", .tropicalReef),
        species("jellyfish", .deepSea),
    ]

    private static func record(
        _ speciesID: String,
        _ theme: SpeciesTheme,
        completedDaysAfterEpoch: Int
    ) -> GalleryRecord {
        GalleryRecord(
            tankID: UUID(),
            tankOrdinal: 1,
            creatureName: "Test \(speciesID)",
            species: species(speciesID, theme),
            theme: theme,
            startedAt: Date(timeIntervalSince1970: 0),
            completedAt: Date(timeIntervalSince1970: TimeInterval(completedDaysAfterEpoch) * 86_400),
            daysToComplete: completedDaysAfterEpoch,
            totalSteps: 40_000,
            seed: 1
        )
    }

    // MARK: Shape

    @Test("empty roster still yields every catalog cell, all uncollected")
    func emptyRosterKeepsEveryCell() {
        let collection = SpeciesCollection.make(catalog: Self.catalog, records: [])

        #expect(collection.speciesTotal == 5)
        #expect(collection.speciesCollected == 0)
        #expect(collection.biomeTotal == 3)
        #expect(collection.biomesComplete == 0)
        #expect(collection.hasNoCreatures)
        #expect(collection.sections.allSatisfy { $0.entries.allSatisfy { !$0.isCollected } })
    }

    @Test("sections follow SpeciesTheme.allCases order and entries follow catalog order")
    func ordering() {
        let collection = SpeciesCollection.make(catalog: Self.catalog, records: [])

        #expect(collection.sections.map(\.theme) == [.freshwater, .tropicalReef, .deepSea])
        #expect(collection.sections[0].entries.map(\.id) == ["goldfish", "betta"])
        #expect(collection.sections[1].entries.map(\.id) == ["clownfish", "octopus"])
    }

    @Test("a theme absent from the catalog produces no section")
    func absentThemeIsDropped() {
        let collection = SpeciesCollection.make(
            catalog: [Self.species("goldfish", .freshwater)],
            records: []
        )

        #expect(collection.sections.map(\.theme) == [.freshwater])
        #expect(collection.biomeTotal == 1)
    }

    // MARK: The join

    @Test("duplicates of one species collapse into a single entry, newest-matured first")
    func duplicatesCollapseAndSort() throws {
        let oldest = Self.record("goldfish", .freshwater, completedDaysAfterEpoch: 1)
        let newest = Self.record("goldfish", .freshwater, completedDaysAfterEpoch: 30)
        let middle = Self.record("goldfish", .freshwater, completedDaysAfterEpoch: 10)

        let collection = SpeciesCollection.make(
            catalog: Self.catalog,
            records: [oldest, newest, middle]
        )
        let entry = try #require(collection.entry(forSpeciesID: "goldfish"))

        #expect(entry.raisedCount == 3)
        #expect(entry.isCollected)
        #expect(entry.records.map(\.id) == [newest.id, middle.id, oldest.id])
        // Three creatures of one species is still one species collected.
        #expect(collection.speciesCollected == 1)
    }

    @Test("a record whose species id is absent from the catalog contributes no cell")
    func unknownSpeciesIsSkipped() {
        let stranger = Self.record("sea-pig", .deepSea, completedDaysAfterEpoch: 5)
        let collection = SpeciesCollection.make(catalog: Self.catalog, records: [stranger])

        #expect(collection.speciesTotal == 5)
        #expect(collection.speciesCollected == 0)
        #expect(collection.entry(forSpeciesID: "sea-pig") == nil)
    }

    @Test("filling every species in a biome marks it complete")
    func biomeCompletion() {
        let collection = SpeciesCollection.make(
            catalog: Self.catalog,
            records: [
                Self.record("goldfish", .freshwater, completedDaysAfterEpoch: 1),
                Self.record("betta", .freshwater, completedDaysAfterEpoch: 2),
                Self.record("clownfish", .tropicalReef, completedDaysAfterEpoch: 3),
            ]
        )

        #expect(collection.speciesCollected == 3)
        #expect(collection.biomesComplete == 1)
        #expect(collection.sections[0].isComplete)
        #expect(collection.sections[0].remaining == 0)
        #expect(collection.sections[1].isComplete == false)
        #expect(collection.sections[1].remaining == 1)
    }

    @Test("a section with no entries is never complete")
    func emptySectionIsNotComplete() {
        let section = SpeciesCollection.Section(theme: .amazon, entries: [])

        #expect(section.total == 0)
        #expect(section.isComplete == false)
    }

    // MARK: The header nudge

    @Test("closestSection picks the incomplete biome needing the fewest species")
    func closestSectionPicksFewestRemaining() {
        // freshwater 1 of 2 remaining, tropicalReef 2 remaining, deepSea 1 remaining.
        let collection = SpeciesCollection.make(
            catalog: Self.catalog,
            records: [Self.record("goldfish", .freshwater, completedDaysAfterEpoch: 1)]
        )

        #expect(collection.closestSection()?.theme == .freshwater)
    }

    @Test("closestSection ties resolve to the earliest biome, so the nudge doesn't flicker")
    func closestSectionTieBreaksOnCatalogOrder() {
        // freshwater and deepSea both sit at 1 remaining; tropicalReef at 2.
        let collection = SpeciesCollection.make(
            catalog: Self.catalog,
            records: [Self.record("goldfish", .freshwater, completedDaysAfterEpoch: 1)]
        )
        let freshwater = collection.sections[0]
        let deepSea = collection.sections[2]

        #expect(freshwater.remaining == deepSea.remaining)
        #expect(collection.closestSection()?.theme == .freshwater)
    }

    @Test("closestSection skips completed biomes")
    func closestSectionSkipsCompleted() {
        let collection = SpeciesCollection.make(
            catalog: Self.catalog,
            records: [
                Self.record("goldfish", .freshwater, completedDaysAfterEpoch: 1),
                Self.record("betta", .freshwater, completedDaysAfterEpoch: 2),
                Self.record("jellyfish", .deepSea, completedDaysAfterEpoch: 3),
            ]
        )

        // Freshwater is done and deepSea is done, leaving only the reef.
        #expect(collection.closestSection()?.theme == .tropicalReef)
    }

    /// It used to skip the paid biomes for a free user. Under the hard paywall
    /// anyone who can see the Gallery can start any biome, so once Freshwater is
    /// done the nudge must move on to one of the others rather than disappear.
    @Test("every biome is a nudge candidate - none is held back as locked")
    func closestSectionConsidersEveryBiome() {
        // Freshwater complete; the reef needs two more, the deep sea one.
        let collection = SpeciesCollection.make(
            catalog: Self.catalog,
            records: [
                Self.record("goldfish", .freshwater, completedDaysAfterEpoch: 1),
                Self.record("betta", .freshwater, completedDaysAfterEpoch: 2),
            ]
        )

        #expect(collection.closestSection()?.theme == .deepSea)
    }

    @Test("closestSection is nil when the whole catalog is collected")
    func closestSectionNilWhenComplete() {
        let collection = SpeciesCollection.make(
            catalog: Self.catalog,
            records: Self.catalog.enumerated().map { index, item in
                Self.record(item.id, item.theme, completedDaysAfterEpoch: index + 1)
            }
        )

        #expect(collection.speciesCollected == 5)
        #expect(collection.biomesComplete == 3)
        #expect(collection.closestSection() == nil)
    }
}
