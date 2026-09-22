import Foundation
import Testing

@testable import Models

/// Covers `GalleryRecord.dailyEffort` - the per-tank breakdown series frozen at
/// archival. It must round-trip through Codable, and (the additive-schema
/// guarantee the gallery relies on) a record encoded before the field existed
/// must still decode, with `dailyEffort` defaulting to empty.
///
/// Also the retired keys an older record still carries: they are ignored on decode
/// rather than rejected, so every archived record keeps reading.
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
            seed: 1,
            dailyEffort: dailyEffort
        )
    }

    @Test("dailyEffort round-trips through Codable")
    func dailyEffortRoundTrips() throws {
        let original = Self.record(dailyEffort: [
            DayEffort(steps: 5_000),
            DayEffort(steps: 12_000),
        ])

        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(GalleryRecord.self, from: data)

        #expect(decoded == original)
        #expect(decoded.dailyEffort == original.dailyEffort)
    }

    @Test("a record encoded without dailyEffort decodes to an empty series")
    func decodesMissingDailyEffortAsEmpty() throws {
        let original = Self.record(dailyEffort: [DayEffort(steps: 1)])

        // Drop the key to simulate a record archived before the field existed.
        let encoded = try JSONEncoder().encode(original)
        let object = try JSONSerialization.jsonObject(with: encoded)
        var json = try #require(object as? [String: Any])
        json.removeValue(forKey: "dailyEffort")
        let data = try JSONSerialization.data(withJSONObject: json)

        let decoded = try JSONDecoder().decode(GalleryRecord.self, from: data)

        #expect(decoded.dailyEffort == [])
    }

    // MARK: - Retired keys

    /// Two fields an older build wrote have been removed - the per-tank `totalWaterLogs`
    /// and a per-day count inside `dailyEffort`. Removing a key is safe where renaming one
    /// is not: an unknown key is ignored on decode, so every record archived by that build
    /// still reads, and simply drops those values on the next save.
    @Test("a record stored with the retired keys still decodes, and is saved back without them")
    func retiredKeysDecodeAndAreDropped() throws {
        let record = Self.record(dailyEffort: [DayEffort(steps: 5_000), DayEffort(steps: 12_000)])

        // Re-create what an older build would have written.
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(record))
        var json = try #require(object as? [String: Any])
        json["totalWaterLogs"] = 15
        json["dailyEffort"] = [
            ["steps": 5_000, "waterLogs": 2],
            ["steps": 12_000, "waterLogs": 4],
        ]

        let decoded = try JSONDecoder().decode(
            GalleryRecord.self,
            from: JSONSerialization.data(withJSONObject: json)
        )

        #expect(decoded == record)
        #expect(decoded.dailyEffort.map(\.steps) == [5_000, 12_000])

        let reencoded = try #require(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(decoded)) as? [String: Any]
        )
        #expect(reencoded["totalWaterLogs"] == nil)
        let days = try #require(reencoded["dailyEffort"] as? [[String: Any]])
        #expect(days.allSatisfy { $0["waterLogs"] == nil })
    }

    // MARK: - growthSegmentsPerBar

    /// The growth segment count kept the stored key it had while water drove growth, because
    /// the value it carried then is exactly this one. A renamed key would read every archived
    /// record as missing it, and quietly fall back to the default.
    @Test("the growth segment count is stored under its legacy key, and read back from it")
    func growthSegmentsUseTheLegacyKey() throws {
        let original = GalleryRecord(
            tankID: UUID(),
            tankOrdinal: 1,
            creatureName: "Goldie",
            species: Self.species,
            theme: .freshwater,
            growthSegmentsPerBar: 6,
            startedAt: Date(timeIntervalSince1970: 0),
            completedAt: Date(timeIntervalSince1970: 86_400),
            daysToComplete: 1,
            totalSteps: 50_000,
            seed: 1
        )
        var json = try #require(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any]
        )
        #expect(json["waterSegmentsPerBar"] as? Int == 6)
        #expect(json["growthSegmentsPerBar"] == nil)

        // A record archived by an older build, carrying its bar's segment count.
        json["waterSegmentsPerBar"] = 3
        let decoded = try JSONDecoder().decode(
            GalleryRecord.self,
            from: JSONSerialization.data(withJSONObject: json)
        )
        #expect(decoded.growthSegmentsPerBar == 3)
    }

    // MARK: - Colour morph

    @Test("a record round-trips its colour morph")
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
            seed: 1,
            variantID: "shubunkin"
        )

        let decoded = try JSONDecoder().decode(
            GalleryRecord.self,
            from: JSONEncoder().encode(original)
        )

        #expect(decoded.variantID == "shubunkin")
    }

    /// Every record archived before morphs shipped. `nil` is the correct
    /// reading - a canonical creature.
    ///
    /// It also covers the retired `purchasedMorphs`, which archived records
    /// carry and the model no longer declares: the decoder ignores keys it does
    /// not know, so the read succeeds and the key is dropped on re-encode.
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
            seed: 1,
            variantID: "shubunkin"
        )
        var json = try #require(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(morphed)) as? [String: Any]
        )
        #expect(json["variantID"] != nil, "the field must be encoded, or this proves nothing")
        json.removeValue(forKey: "variantID")
        json["purchasedMorphs"] = ["shubunkin": 42]

        let decoded = try JSONDecoder().decode(
            GalleryRecord.self,
            from: JSONSerialization.data(withJSONObject: json)
        )

        #expect(decoded.variantID == nil)
        #expect(decoded.totalSteps == 50_000, "the rest of the payload is unaffected")

        let reencoded = try #require(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(decoded)) as? [String: Any]
        )
        #expect(reencoded["purchasedMorphs"] == nil, "the retired key is dropped on save")
    }

}
