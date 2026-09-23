import Foundation
import Testing

@testable import Models

/// `Species` decoding and `Species.repointedStageKeys`.
///
/// A species is persisted by value inside every `Tank` and `GalleryRecord`,
/// stage localization keys included. When the bundled catalog moves a stage
/// onto a new key, only creatures started afterwards would pick it up: a tank
/// already running, and every creature already in the gallery, would keep the
/// old name indefinitely. Decoding carries the move forward instead, and these
/// tests pin that it does so for the stage that moved and for nothing else.
struct SpeciesTests {

    /// The genji firefly as it was saved while its larva still borrowed the
    /// larval fishes' key, or as the catalog has it now.
    private static func firefly(larvaKey: String) -> Species {
        Species(
            id: "genji-firefly",
            theme: .satoyama,
            scientificName: "Luciola cruciata",
            conservationStatus: .notEvaluated,
            growthStages: [
                GrowthStage(id: "egg", nameKey: "GrowthStage.Egg"),
                GrowthStage(id: "larva", nameKey: larvaKey),
                GrowthStage(id: "late-instar", nameKey: "GrowthStage.LateInstar"),
                GrowthStage(id: "pupa", nameKey: "GrowthStage.Pupa"),
                GrowthStage(id: "adult", nameKey: "GrowthStage.Adult"),
            ],
            symbolPlaceholder: "ladybug.fill"
        )
    }

    /// A fish that shares the stage id `larva` and keeps the fish key.
    private static let blueTang = Species(
        id: "blue-tang",
        theme: .tropicalReef,
        scientificName: "Paracanthurus hepatus",
        conservationStatus: .leastConcern,
        growthStages: [
            GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
            GrowthStage(id: "larva", nameKey: "GrowthStage.Larva"),
            GrowthStage(id: "juvenile", nameKey: "GrowthStage.Juvenile"),
            GrowthStage(id: "sub-adult", nameKey: "GrowthStage.SubAdult"),
            GrowthStage(id: "mature", nameKey: "GrowthStage.Mature"),
        ],
        symbolPlaceholder: "fish.fill"
    )

    private static func roundTrip<T: Codable>(_ value: T) throws -> T {
        try JSONDecoder().decode(T.self, from: JSONEncoder().encode(value))
    }

    @Test("a firefly saved with the fish larva's key decodes onto the insect key")
    func savedFireflyLarvaIsRepointed() throws {
        let decoded = try Self.roundTrip(Self.firefly(larvaKey: "GrowthStage.Larva"))

        #expect(decoded == Self.firefly(larvaKey: "GrowthStage.InsectLarva"))
        // Only the key moves: the id is a sprite suffix and an analytics value.
        #expect(decoded.growthStages.map(\.id) == ["egg", "larva", "late-instar", "pupa", "adult"])
    }

    @Test("the fish that share the stage id keep the fish key")
    func fishLarvaIsLeftAlone() throws {
        #expect(try Self.roundTrip(Self.blueTang) == Self.blueTang)
    }

    /// Decoding a species that already carries the new key must be a no-op, or
    /// every save and load would drift it further.
    @Test("a species already on the current key decodes unchanged")
    func currentKeyIsStable() throws {
        let current = Self.firefly(larvaKey: "GrowthStage.InsectLarva")
        #expect(try Self.roundTrip(current) == current)
        #expect(try Self.roundTrip(Self.roundTrip(current)) == current)
    }

    @Test("a tank saved before the move names the firefly's larva with the new key")
    func savedTankIsRepointed() throws {
        let tank = Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 2,
            companionSpecies: Self.firefly(larvaKey: "GrowthStage.Larva"),
            companionName: "Hotaru"
        )

        let decoded = try Self.roundTrip(tank)

        #expect(decoded.companionSpecies.growthStage(at: 1).nameKey == "GrowthStage.InsectLarva")
        #expect(decoded.companionName == "Hotaru")
    }

    /// The gallery is where the old key would otherwise have stayed for good:
    /// an archived creature is never replaced the way a running tank is.
    @Test("an archived firefly names its larva stage with the new key")
    func savedGalleryRecordIsRepointed() throws {
        let record = GalleryRecord(
            tankID: UUID(),
            tankOrdinal: 2,
            creatureName: "Hotaru",
            species: Self.firefly(larvaKey: "GrowthStage.Larva"),
            theme: .satoyama,
            startedAt: Date(timeIntervalSince1970: 0),
            completedAt: Date(timeIntervalSince1970: 6 * 86_400),
            daysToComplete: 6,
            totalSteps: 50_000,
            seed: 1
        )

        let decoded = try Self.roundTrip(record)

        #expect(decoded.species.growthStage(at: 1).nameKey == "GrowthStage.InsectLarva")
    }
}
