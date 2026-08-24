import Foundation
import Testing

@testable import Models

/// `ConservationStatus` is persisted by raw value inside every `Tank` and
/// `GalleryRecord` (both hold a `Species` **by value**), so its raw strings are
/// frozen and its decoder has to survive meeting a category it does not know —
/// which happens whenever a newer build writes a record an older build reads.
struct ConservationStatusTests {

    @Test("raw values are frozen - archived species decode by these exact strings")
    func rawValuesAreFrozen() {
        #expect(ConservationStatus.leastConcern.rawValue == "leastConcern")
        #expect(ConservationStatus.nearThreatened.rawValue == "nearThreatened")
        #expect(ConservationStatus.vulnerable.rawValue == "vulnerable")
        #expect(ConservationStatus.endangered.rawValue == "endangered")
        #expect(ConservationStatus.criticallyEndangered.rawValue == "criticallyEndangered")
        #expect(ConservationStatus.dataDeficient.rawValue == "dataDeficient")
        #expect(ConservationStatus.notEvaluated.rawValue == "notEvaluated")
        #expect(ConservationStatus.allCases.count == 7)
    }

    @Test("every known case round-trips through Codable", arguments: ConservationStatus.allCases)
    func knownCasesRoundTrip(status: ConservationStatus) throws {
        let data = try JSONEncoder().encode(status)
        #expect(String(decoding: data, as: UTF8.self) == "\"\(status.rawValue)\"")

        let decoded = try JSONDecoder().decode(ConservationStatus.self, from: data)
        #expect(decoded == status)
    }

    /// The reason the custom `init(from:)` exists. A category this build has
    /// never heard of is, from its point of view, a species with no assessment
    /// it can read — so `notEvaluated` is the honest answer rather than a throw.
    @Test("an unrecognised category decodes as notEvaluated instead of throwing")
    func unknownCategoryFallsBack() throws {
        for raw in ["extinctInTheWild", "regionallyExtinct", "", "LEAST_CONCERN"] {
            let data = Data("\"\(raw)\"".utf8)
            let decoded = try JSONDecoder().decode(ConservationStatus.self, from: data)
            #expect(decoded == .notEvaluated, "\(raw) should fall back")
        }
    }

    /// The failure actually being prevented: a status is one leaf of a much
    /// larger persisted record, so without the fallback a single unfamiliar
    /// string fails the whole `Species` — and with it the tank or gallery entry
    /// that embeds it — rather than degrading one badge.
    @Test("an unknown status does not fail the Species that contains it")
    func unknownStatusDoesNotFailEnclosingSpecies() throws {
        let species = Species(
            id: "sea-pig",
            theme: .deepSea,
            scientificName: "Scotoplanes globosa",
            conservationStatus: .notEvaluated,
            growthStages: [GrowthStage(id: "adult", nameKey: "GrowthStage.Adult")],
            symbolPlaceholder: "oval.fill"
        )

        let encoded = try JSONEncoder().encode(species)
        let tampered = Data(
            String(decoding: encoded, as: UTF8.self)
                .replacingOccurrences(of: "\"notEvaluated\"", with: "\"someFutureCategory\"")
                .utf8
        )

        let decoded = try JSONDecoder().decode(Species.self, from: tampered)
        #expect(decoded.conservationStatus == .notEvaluated)
        #expect(decoded.id == "sea-pig")
        #expect(decoded.scientificName == "Scotoplanes globosa")
        #expect(decoded.growthStages.count == 1)
    }
}
