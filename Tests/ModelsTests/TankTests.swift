import Foundation
import Testing

@testable import Models

/// Covers `Tank.allowsNewTank(currentTank:)` - the shared mid-tank-abandonment
/// guard. Both the Tank tab's new-tank flow and the species detail's
/// "raise this one next" CTA read this one predicate, so a regression here
/// silently either lets a live tank be destroyed or kills the CTA forever.
struct TankTests {

    private static let species = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        growthStages: [GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling")],
        symbolPlaceholder: "fish"
    )

    /// A real five-stage ladder, because the stage-floor tests below are entirely about
    /// movement along one and the single-stage `species` above has nowhere to move.
    private static let ladderedSpecies = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        growthStages: [
            GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
            GrowthStage(id: "fry", nameKey: "GrowthStage.Fry"),
            GrowthStage(id: "juvenile", nameKey: "GrowthStage.Juvenile"),
            GrowthStage(id: "sub-adult", nameKey: "GrowthStage.SubAdult"),
            GrowthStage(id: "mature", nameKey: "GrowthStage.Mature"),
        ],
        symbolPlaceholder: "fish"
    )

    private static func tank(completedAt: Date?) -> Tank {
        Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: species,
            companionName: "Goldie",
            completedAt: completedAt
        )
    }

    @Test("no tank at all allows a new one")
    func nilTankAllows() {
        #expect(Tank.allowsNewTank(currentTank: nil))
    }

    @Test("an in-progress tank blocks a new one")
    func activeTankBlocks() {
        let active = Self.tank(completedAt: nil)

        #expect(active.isCompleted == false)
        #expect(Tank.allowsNewTank(currentTank: active) == false)
    }

    @Test("a completed tank awaiting its replacement allows a new one")
    func completedTankAllows() {
        let completed = Self.tank(completedAt: Date(timeIntervalSince1970: 86_400))

        #expect(completed.isCompleted)
        #expect(Tank.allowsNewTank(currentTank: completed))
    }

    // MARK: - dailyWaterLogCap

    @Test("the daily water cap round-trips through Codable")
    func dailyCapRoundTrips() throws {
        let tank = Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: Self.species,
            dailyWaterLogCap: 4,
            companionName: "Goldie"
        )

        let decoded = try JSONDecoder().decode(Tank.self, from: JSONEncoder().encode(tank))

        #expect(decoded.dailyWaterLogCap == 4)
    }

    /// The whole reason the cap is a snapshot rather than a live rule: a tank
    /// persisted before it shipped must keep crediting every log it already
    /// credited, or its creature walks backwards on the update that introduces
    /// the cap.
    ///
    /// The legacy payload is built by encoding a current tank and deleting the
    /// key, rather than by hand-writing JSON - a literal would also be asserting
    /// the shape of `Species`, which is not what this test is about and would
    /// break on an unrelated catalog change.
    @Test("a tank persisted without a cap decodes uncapped")
    func legacyTankDecodesUncapped() throws {
        let capped = Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 3,
            companionSpecies: Self.species,
            dailyWaterLogCap: 4,
            companionName: "Goldie"
        )
        var json = try #require(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(capped)) as? [String: Any]
        )
        #expect(json["dailyWaterLogCap"] != nil, "the field must be encoded, or this proves nothing")
        json.removeValue(forKey: "dailyWaterLogCap")

        let decoded = try JSONDecoder().decode(
            Tank.self,
            from: JSONSerialization.data(withJSONObject: json)
        )

        #expect(decoded.dailyWaterLogCap == nil)
        // Everything else still decodes, so an absent cap is an additive
        // default rather than a broken payload.
        #expect(decoded.tankOrdinal == 3)
        #expect(decoded.companionName == "Goldie")
    }

    /// The floor's whole job in one test: the drawn stage follows the segment up and refuses
    /// to follow it back down.
    ///
    /// Segment 3 against a floor of 3 is the case that matters, because it is what a deletion
    /// produces - the bar recedes to 1 and the creature stays where the user last saw it.
    @Test("the drawn stage follows the segment up and never back down")
    func drawnStageIsFlooredByTheFurthestReached() {
        var tank = Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: Self.ladderedSpecies,
            companionName: "Goldie"
        )
        let lastIndex = Self.ladderedSpecies.growthStages.count - 1

        #expect(tank.displayedStageIndex(forWaterSegment: 0) == 0)
        #expect(tank.displayedStageIndex(forWaterSegment: 2) == 2, "no floor yet, so it derives")

        // Hoisted out of `#expect`, which expands its argument into a closure that captures
        // `tank` immutably - a mutating call inside the macro does not compile.
        let raised = tank.raiseStageFloor(to: 3)
        #expect(raised)
        #expect(tank.displayedStageIndex(forWaterSegment: 1) == 3, "a deletion must not un-grow it")
        #expect(tank.displayedStageIndex(forWaterSegment: lastIndex) == lastIndex,
                "and it still follows the segment further up")

        let refused = tank.raiseStageFloor(to: 2)
        #expect(refused == false, "the floor only ever rises")
        #expect(tank.highestStageIndexReached == 3)

        // Clamped to this species's own ladder, so a floor recorded against a longer one - a
        // catalog revision, a corrupted payload - can never index past the end of it.
        tank.raiseStageFloor(to: lastIndex + 5)
        #expect(tank.displayedStageIndex(forWaterSegment: 0) == lastIndex)
    }

    /// Mirrors the cap's decode test. An absent floor is "none recorded", which is the right
    /// reading for a tank started before this shipped: it is unprotected until its next
    /// advance or its next deletion records one, rather than being handed a wrong floor.
    @Test("a tank persisted without a stage floor decodes with none")
    func legacyTankDecodesWithNoStageFloor() throws {
        var floored = Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 3,
            companionSpecies: Self.ladderedSpecies,
            companionName: "Goldie"
        )
        floored.raiseStageFloor(to: 2)
        var json = try #require(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(floored)) as? [String: Any]
        )
        #expect(json["highestStageIndexReached"] != nil, "the field must be encoded, or this proves nothing")
        json.removeValue(forKey: "highestStageIndexReached")

        let decoded = try JSONDecoder().decode(
            Tank.self,
            from: JSONSerialization.data(withJSONObject: json)
        )

        #expect(decoded.highestStageIndexReached == 0)
        #expect(decoded.displayedStageIndex(forWaterSegment: 1) == 1, "so it derives, unfloored")
        #expect(decoded.tankOrdinal == 3)
        #expect(decoded.companionName == "Goldie")
    }

    /// `nil` is "uncapped"; a zero or negative cap would credit nothing and
    /// freeze the creature forever, so it floors rather than being taken
    /// literally. The two are deliberately different answers.
    @Test(
        "a non-positive cap floors at 1 while nil stays uncapped",
        arguments: [(Int?.none, Int?.none), (0, 1), (-3, 1), (4, 4)] as [(Int?, Int?)]
    )
    func capFloors(input: Int?, expected: Int?) {
        let tank = Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: Self.species,
            dailyWaterLogCap: input
        )

        #expect(tank.dailyWaterLogCap == expected)
    }
}
