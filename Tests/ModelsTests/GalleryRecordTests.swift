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
}
