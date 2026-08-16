import AppDependencies
import Models
import Testing

@testable import SharedUI

/// `SceneOverlay` decides whether over-water chrome renders dark or white text
/// in Light mode. It is a hand-maintained set of journey ids, which gives it two
/// failure modes that nothing else catches: a **typo** silently falls through to
/// white text on a pale scene (unreadable), and a **missing** entry does the
/// same for a journey someone forgot to add.
struct SceneOverlayTests {

    private let journeys = BundledJourneyRepository()

    /// The typo guard. Every id in the set must name a journey that actually
    /// exists — otherwise the entry does nothing at all, and the only symptom is
    /// washed-out chrome on one scene.
    @Test("every id in the brightness set names a real bundled journey")
    func noStaleOrMistypedIDs() {
        let known = Set(journeys.allJourneys().map(\.id))
        for id in SceneOverlay.brightInLightJourneyIDs {
            #expect(known.contains(id), "\(id) is not a bundled journey id")
        }
    }

    @Test("the four pale Satoyama journeys take dark chrome in Light mode")
    func paleSatoyamaJourneysAreBright() {
        for id in ["dragon-gate", "petal-raft", "maple-fall", "snow-viewing"] {
            #expect(SceneOverlay.isBrightInLightMode(journeyID: id), "\(id) should be bright")
        }
    }

    /// **The deliberate omission.** `firefly-dusk` is the one Satoyama scene dark
    /// enough in Light mode to want white chrome — that is the entire point of a
    /// dusk palette. Adding it to "finish the set" would put dark text on deep
    /// purple water, so this test exists to make that edit fail.
    @Test("firefly-dusk stays out of the set and keeps white chrome")
    func fireflyDuskIsDeliberatelyExcluded() {
        #expect(SceneOverlay.isBrightInLightMode(journeyID: "firefly-dusk") == false)
    }

    @Test("the marine journeys' brightness is unchanged")
    func marineJourneysUnchanged() {
        for id in ["freshwater-drift", "quiet-pond", "tropical-reef-swim", "sunset-reef"] {
            #expect(SceneOverlay.isBrightInLightMode(journeyID: id), "\(id) should be bright")
        }
        for id in ["moonlit-reef", "deep-sea-descent", "bioluminescent-drift", "marine-snow"] {
            #expect(SceneOverlay.isBrightInLightMode(journeyID: id) == false, "\(id) should be dark")
        }
    }

    /// Every bundled journey has to land on one side or the other deliberately.
    /// This is the "forgot to add it" guard: it does not assert which side, only
    /// that the catalog and the set are reasoned about together.
    @Test("every bundled journey is accounted for in the brightness decision")
    func everyJourneyIsClassified() {
        let bright = SceneOverlay.brightInLightJourneyIDs
        let dark = Set(journeys.allJourneys().map(\.id)).subtracting(bright)
        #expect(bright.count == 8, "8 pale scenes")
        #expect(dark.count == 5, "5 dark scenes: 4 marine + firefly-dusk")
        #expect(dark.contains("firefly-dusk"))
    }

    /// An id the set has never heard of falls through to white chrome. That is
    /// the right default — every scene in the app is dark enough for white in
    /// Dark mode, and a new journey is more likely to be dark water than pale.
    @Test("an unknown journey id defaults to white chrome")
    func unknownIDDefaultsToWhite() {
        #expect(SceneOverlay.isBrightInLightMode(journeyID: "kelp-forest") == false)
    }
}
