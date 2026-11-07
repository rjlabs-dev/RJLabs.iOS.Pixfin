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

    // MARK: - Weather

    private static func riverStormTank(completedAt: Date?) -> Tank {
        Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: species,
            journeyID: "river-storm",
            companionName: "Goldie",
            completedAt: completedAt
        )
    }

    @Test("a running River Storm tank blocks weather, a finished one and any other journey do not")
    func blocksWeatherOnlyWhileRiverStormRuns() {
        #expect(Self.riverStormTank(completedAt: nil).blocksWeather)
        #expect(!Self.riverStormTank(completedAt: Date(timeIntervalSince1970: 86_400)).blocksWeather)
        #expect(!Self.tank(completedAt: nil).blocksWeather)
    }

    @Test("a saved River Storm tank decodes as River Storm rather than moving to another journey")
    func riverStormSurvivesARoundTrip() throws {
        let data = try JSONEncoder().encode(Self.riverStormTank(completedAt: nil))
        #expect(try JSONDecoder().decode(Tank.self, from: data).journeyID == "river-storm")
    }

    // MARK: - Drawn stage

    /// The creature is drawn at exactly the stage its steps have earned - it follows the
    /// segment up AND back down.
    ///
    /// There used to be a floor under this (`highestStageIndexReached`), so a segment that
    /// came down left the creature where it was. That was dropped when growth became
    /// steps-only: the creature is as grown as the walking behind it, and a step count that
    /// falls - samples deleted in Health, a re-anchored observer's first zero - draws it
    /// lower until the steps return. Crossing memory, not the drawn stage, is what stops
    /// that round trip being counted as growth.
    @Test("the drawn stage follows the segment in both directions")
    func drawnStageFollowsTheSegment() {
        let tank = Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: Self.ladderedSpecies,
            companionName: "Goldie"
        )
        let lastIndex = Self.ladderedSpecies.growthStages.count - 1

        #expect(tank.displayedStageIndex(forGrowthSegment: 0) == 0)
        #expect(tank.displayedStageIndex(forGrowthSegment: 2) == 2)
        #expect(tank.displayedStageIndex(forGrowthSegment: 1) == 1, "and back down with it")

        // Clamped to this species's own ladder, so a segment count snapshotted against a
        // longer one - a catalog revision, a corrupted payload - can never index past the end.
        #expect(tank.displayedStageIndex(forGrowthSegment: lastIndex + 5) == lastIndex)
        #expect(tank.displayedStageIndex(forGrowthSegment: -3) == 0)
    }

    // MARK: - Retired keys

    /// A tank written by a build that still had the retired fields must still decode.
    ///
    /// `dailyWaterLogCap` and `highestStageIndexReached` were removed from the model when
    /// growth became steps-only, and `purchasedMorphs` when the colour morph stopped costing
    /// money; tanks on disk and in iCloud carry all three. The decoder ignores keys it does not
    /// know, so they are dropped on the next save rather than failing the read - which is the
    /// whole reason removing a key is safe where renaming one is not.
    @Test("a tank carrying the retired keys decodes, and drops them on re-encode")
    func retiredKeysDecodeAndAreDropped() throws {
        let tank = Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 3,
            companionSpecies: Self.ladderedSpecies,
            companionName: "Goldie"
        )
        var json = try #require(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(tank)) as? [String: Any]
        )
        json["dailyWaterLogCap"] = 4
        json["highestStageIndexReached"] = 3
        json["purchasedMorphs"] = ["shubunkin": 42]

        let decoded = try JSONDecoder().decode(
            Tank.self,
            from: JSONSerialization.data(withJSONObject: json)
        )

        #expect(decoded.tankOrdinal == 3)
        #expect(decoded.companionName == "Goldie")
        // The retired floor is gone rather than honoured: segment 1 draws stage 1, not the 3
        // the payload carried.
        #expect(decoded.displayedStageIndex(forGrowthSegment: 1) == 1)

        let reencoded = try #require(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(decoded)) as? [String: Any]
        )
        #expect(reencoded["dailyWaterLogCap"] == nil)
        #expect(reencoded["highestStageIndexReached"] == nil)
        #expect(reencoded["purchasedMorphs"] == nil)
    }

    // MARK: - growthSegmentsPerBar

    /// The growth segment count kept the stored key it had while water drove growth, because
    /// the value it carried then is exactly this one. A renamed key would read every tank
    /// already on disk and in iCloud as missing it, and quietly fall back to the default.
    @Test("the growth segment count is stored under its legacy key, and read back from it")
    func growthSegmentsUseTheLegacyKey() throws {
        let tank = Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: Self.ladderedSpecies,
            growthSegmentsPerBar: 6,
            companionName: "Goldie"
        )
        var json = try #require(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(tank)) as? [String: Any]
        )
        #expect(json["waterSegmentsPerBar"] as? Int == 6)
        #expect(json["growthSegmentsPerBar"] == nil)

        // A tank written by an older build, carrying its bar's segment count.
        json["waterSegmentsPerBar"] = 3
        let legacy = try JSONDecoder().decode(
            Tank.self,
            from: JSONSerialization.data(withJSONObject: json)
        )
        #expect(legacy.growthSegmentsPerBar == 3)

        // And one from before the field existed at all takes the v1 default.
        json.removeValue(forKey: "waterSegmentsPerBar")
        let older = try JSONDecoder().decode(
            Tank.self,
            from: JSONSerialization.data(withJSONObject: json)
        )
        #expect(older.growthSegmentsPerBar == 5)
    }

    // MARK: - sanitizedCompanionName

    @Test(
        "sanitizedCompanionName strips newlines, then clamps to the cap",
        arguments: [
            // Untouched.
            ("Goldie", "Goldie"),
            // A return in a wrapping field. Removed, not spaced: the user typed
            // "Goldie" and pressed Return, so Return reads as a no-op.
            ("Gol\ndie", "Goldie"),
            ("Gol\r\ndie", "Goldie"),
            // Several, including leading and trailing - trimming is the caller's
            // job at commit time, not this function's.
            ("\na\n\nb\n", "ab"),
            // Length, in Characters.
            (String(repeating: "a", count: 40), String(repeating: "a", count: 32)),
            // Newlines first, THEN the clamp - otherwise a name padded with
            // returns loses real characters to invisible ones.
            (String(repeating: "\n", count: 20) + String(repeating: "b", count: 32),
             String(repeating: "b", count: 32)),
        ] as [(String, String)]
    )
    func sanitizesNames(input: String, expected: String) {
        #expect(Tank.sanitizedCompanionName(input) == expected)
    }

    /// The cap counts what the user sees, not what the encoder emits. A family
    /// emoji is 11 UTF-16 units and 25 UTF-8 bytes but one Character, so 32 of
    /// them must survive intact - a limit written against `utf8.count` cuts this
    /// to pieces and this is where it fails.
    @Test("the cap counts Characters, so 32 emoji survive")
    func capCountsGraphemeClusters() {
        let emoji = String(
            repeating: "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}",
            count: Tank.companionNameMaxLength
        )
        #expect(emoji.count == Tank.companionNameMaxLength)
        #expect(Tank.sanitizedCompanionName(emoji) == emoji)
    }

    /// Idempotent, which is what lets the reducers use it as their own
    /// "is this already valid?" test. If sanitizing a sanitized name changed it,
    /// the binding case would dispatch forever.
    @Test("sanitizing is idempotent")
    func sanitizingIsIdempotent() {
        for raw in ["Goldie", "a\nb", String(repeating: "x", count: 40), ""] {
            let once = Tank.sanitizedCompanionName(raw)
            #expect(Tank.sanitizedCompanionName(once) == once)
        }
    }

    // MARK: - Colour morph

    @Test("a tank round-trips its colour morph")
    func morphRoundTrips() throws {
        let tank = Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: Self.species,
            companionName: "Goldie",
            variantID: "shubunkin"
        )

        let decoded = try JSONDecoder().decode(Tank.self, from: JSONEncoder().encode(tank))

        #expect(decoded.variantID == "shubunkin")
    }

    /// Every tank persisted before morphs shipped, which is all of them. The
    /// additive-decode rule is what keeps those decoding at all, and `nil` is
    /// the correct reading: a canonical creature.
    @Test("a tank persisted before morphs decodes canonical rather than failing")
    func legacyTankDecodesCanonical() throws {
        let morphed = Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 3,
            companionSpecies: Self.species,
            companionName: "Goldie",
            variantID: "shubunkin"
        )
        var json = try #require(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(morphed)) as? [String: Any]
        )
        #expect(json["variantID"] != nil, "the field must be encoded, or this proves nothing")
        json.removeValue(forKey: "variantID")

        let decoded = try JSONDecoder().decode(
            Tank.self,
            from: JSONSerialization.data(withJSONObject: json)
        )

        #expect(decoded.variantID == nil)
        #expect(decoded.tankOrdinal == 3, "the rest of the payload is unaffected")
    }

}
