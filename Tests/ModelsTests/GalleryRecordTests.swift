import Foundation
import Testing

@testable import Models

/// Covers `GalleryRecord.dailyEffort` — the per-tank breakdown series frozen at
/// archival. It must round-trip through Codable, and (the additive-schema
/// guarantee the gallery relies on) a record encoded before the field existed
/// must still decode, with `dailyEffort` defaulting to empty.
struct GalleryRecordTests {

    private static let species = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        growthStages: [GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling")],
        symbolPlaceholder: "fish"
    )

    private static func record(dailyEffort: [DayEffort]) -> GalleryRecord {
        GalleryRecord(
            tankID: UUID(),
            tankOrdinal: 1,
            creatureName: "Goldie",
            species: species,
            theme: .freshwater,
            startedAt: Date(timeIntervalSince1970: 0),
            completedAt: Date(timeIntervalSince1970: 86_400),
            daysToComplete: 1,
            totalSteps: 50_000,
            totalWaterLogs: 15,
            seed: 1,
            dailyEffort: dailyEffort
        )
    }

    @Test("dailyEffort round-trips through Codable")
    func dailyEffortRoundTrips() throws {
        let original = Self.record(dailyEffort: [
            DayEffort(steps: 5_000, waterLogs: 2),
            DayEffort(steps: 12_000, waterLogs: 4),
        ])

        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(GalleryRecord.self, from: data)

        #expect(decoded == original)
        #expect(decoded.dailyEffort == original.dailyEffort)
    }

    @Test("a record encoded without dailyEffort decodes to an empty series")
    func decodesMissingDailyEffortAsEmpty() throws {
        let original = Self.record(dailyEffort: [DayEffort(steps: 1, waterLogs: 1)])

        // Drop the key to simulate a record archived before the field existed.
        let encoded = try JSONEncoder().encode(original)
        let object = try JSONSerialization.jsonObject(with: encoded)
        var json = try #require(object as? [String: Any])
        json.removeValue(forKey: "dailyEffort")
        let data = try JSONSerialization.data(withJSONObject: json)

        let decoded = try JSONDecoder().decode(GalleryRecord.self, from: data)

        #expect(decoded.dailyEffort == [])
    }

    // MARK: - Colour morph

    @Test("a record round-trips its colour morph and the transaction that paid for it")
    func morphRoundTrips() throws {
        let original = GalleryRecord(
            tankID: UUID(),
            tankOrdinal: 1,
            creatureName: "Goldie",
            species: Self.species,
            theme: .freshwater,
            startedAt: Date(timeIntervalSince1970: 0),
            completedAt: Date(timeIntervalSince1970: 86_400),
            daysToComplete: 1,
            totalSteps: 50_000,
            totalWaterLogs: 15,
            seed: 1,
            variantID: "shubunkin",
            purchasedMorphs: ["shubunkin": 42]
        )

        let decoded = try JSONDecoder().decode(
            GalleryRecord.self,
            from: JSONEncoder().encode(original)
        )

        #expect(decoded.variantID == "shubunkin")
        #expect(decoded.purchasedMorphs == ["shubunkin": 42])
    }

    /// Every record archived before morphs shipped. `nil` is the correct
    /// reading - a canonical creature - and it is also what keeps those records
    /// subject to the free-tier cap, which only exempts purchased ones.
    @Test("a record archived before morphs decodes canonical rather than failing")
    func legacyRecordDecodesCanonical() throws {
        let morphed = GalleryRecord(
            tankID: UUID(),
            tankOrdinal: 1,
            creatureName: "Goldie",
            species: Self.species,
            theme: .freshwater,
            startedAt: Date(timeIntervalSince1970: 0),
            completedAt: Date(timeIntervalSince1970: 86_400),
            daysToComplete: 1,
            totalSteps: 50_000,
            totalWaterLogs: 15,
            seed: 1,
            variantID: "shubunkin",
            purchasedMorphs: ["shubunkin": 42]
        )
        var json = try #require(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(morphed)) as? [String: Any]
        )
        #expect(json["variantID"] != nil, "the field must be encoded, or this proves nothing")
        json.removeValue(forKey: "variantID")
        json.removeValue(forKey: "purchasedMorphs")

        let decoded = try JSONDecoder().decode(
            GalleryRecord.self,
            from: JSONSerialization.data(withJSONObject: json)
        )

        #expect(decoded.variantID == nil)
        #expect(decoded.purchasedMorphs.isEmpty)
        #expect(decoded.totalWaterLogs == 15, "the rest of the payload is unaffected")
    }

}
