import AppDependencies
import Models
import SwiftUI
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

    @Test("Amazon's two daylight journeys take dark chrome in Light mode")
    func amazonDaylightJourneysAreBright() {
        for id in ["flooded-forest", "emerald-shallows"] {
            #expect(SceneOverlay.isBrightInLightMode(journeyID: id), "\(id) should be bright")
        }
    }

    @Test("the legacy River Storm id uses Emerald Shallows' bright backdrop")
    func legacyRiverStormIsBright() {
        #expect(SceneOverlay.isBrightInLightMode(journeyID: "river-storm"))
    }

    /// **The deliberate omissions, and there are three.** Each is a night scene
    /// dark enough in Light mode to want white chrome — that is the entire point
    /// of a dusk or blackwater palette. Measured at the top stop in Light
    /// appearance they run firefly-dusk V77, night-lilies V68, blackwater-night
    /// V58, all well under the V85+ of every id in the set. Adding any of them to
    /// "finish the set" would put dark text on deep purple water, so this test
    /// exists to make that edit fail.
    @Test("the three night journeys stay out of the set and keep white chrome")
    func nightJourneysAreDeliberatelyExcluded() {
        for id in ["firefly-dusk", "blackwater-night", "night-lilies"] {
            #expect(
                SceneOverlay.isBrightInLightMode(journeyID: id) == false,
                "\(id) is a night scene and should keep white chrome"
            )
        }
    }

    @Test("the marine journeys' brightness is unchanged")
    func marineJourneysUnchanged() {
        for id in ["freshwater-drift", "quiet-pond", "tropical-reef-swim", "sunset-reef"] {
            #expect(SceneOverlay.isBrightInLightMode(journeyID: id), "\(id) should be bright")
        }
        for id in ["moonlit-reef", "deep-sea-descent", "bioluminescent-drift", "marine-snow", "still-water"] {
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
        #expect(bright.count == 10, "10 pale scenes")
        #expect(dark.count == 8, "8 dark scenes: 4 marine + still-water + the 3 night journeys")
        for id in ["firefly-dusk", "blackwater-night", "night-lilies"] {
            #expect(dark.contains(id))
        }
    }

    /// An id the set has never heard of falls through to white chrome. That is
    /// the right default — every scene in the app is dark enough for white in
    /// Dark mode, and a new journey is more likely to be dark water than pale.
    @Test("an unknown journey id defaults to white chrome")
    func unknownIDDefaultsToWhite() {
        #expect(SceneOverlay.isBrightInLightMode(journeyID: "kelp-forest") == false)
    }
}

/// `navigationBarColorScheme` is the nav-bar half of the same decision, pulled
/// out of the `ViewModifier` so the "default chrome" case is a **value** (`nil`)
/// rather than a branch that skips the modifier.
///
/// That distinction is what these tests exist to hold. A branch makes the
/// modifier a `_ConditionalContent`, so flipping it re-identifies the whole
/// subtree the screen root wraps and the wrapped `ScrollView` is rebuilt at
/// offset zero. The new-tank flow's theme and scene pickers apply this at their
/// root over a journey that changes as the user selects, so a selection that
/// crossed the brightness line threw the list back to the top mid-scroll.
/// Nothing in a unit test can assert view identity directly - what it can assert
/// is that every input lands on a `ColorScheme?`, which is only expressible as
/// one unconditional modifier.
struct SceneOverlayNavigationBarTests {

    /// The case the whole fix turns on: the default adaptive chrome is `nil`,
    /// i.e. still a value handed to `toolbarColorScheme`. If this ever needs to
    /// mean "don't apply the modifier", the bug is back.
    @Test("a bright scene in Light mode asks for the system's own chrome, as nil")
    func brightSceneInLightModeIsNil() {
        #expect(SceneOverlay.navigationBarColorScheme(
            liveGlass: true,
            colorScheme: .light,
            backdropIsBrightInLight: true
        ) == nil)
    }

    @Test("a dark scene in Light mode forces white chrome")
    func darkSceneInLightModeForcesDark() {
        #expect(SceneOverlay.navigationBarColorScheme(
            liveGlass: true,
            colorScheme: .light,
            backdropIsBrightInLight: false
        ) == .dark)
    }

    /// Every scene is dark enough for white chrome in Dark mode, so the
    /// brightness flag has no say there - which is also why the picker bug only
    /// reproduced in Light appearance.
    @Test("Dark mode forces white chrome whatever the scene's Light-mode brightness")
    func darkModeIgnoresBrightness() {
        for bright in [true, false] {
            #expect(SceneOverlay.navigationBarColorScheme(
                liveGlass: true,
                colorScheme: .dark,
                backdropIsBrightInLight: bright
            ) == .dark)
        }
    }

    /// Snapshots and Reduce Transparency render an opaque light panel rather
    /// than glass, so the water's brightness is irrelevant and the adaptive
    /// chrome is correct in both appearances.
    @Test("the opaque fallback always takes the system's own chrome")
    func fallbackAlwaysAdaptive() {
        for scheme in [ColorScheme.light, .dark] {
            for bright in [true, false] {
                #expect(SceneOverlay.navigationBarColorScheme(
                    liveGlass: false,
                    colorScheme: scheme,
                    backdropIsBrightInLight: bright
                ) == nil)
            }
        }
    }

    /// The picker regression in journey terms: within one flow the selected
    /// theme's scene decides the chrome, and Deep Sea is the only theme of five
    /// that crosses the line. Selecting it has to change the *value* this
    /// returns and nothing else.
    @Test("Deep Sea is the one theme whose scene crosses the Light-mode line")
    func deepSeaIsTheOutlier() {
        let defaults = [
            "freshwater-drift":  ColorScheme?.none,
            "flooded-forest":    ColorScheme?.none,
            "tropical-reef-swim": ColorScheme?.none,
            "dragon-gate":       ColorScheme?.none,
            "deep-sea-descent":  ColorScheme?.some(.dark),
        ]
        for (journeyID, expected) in defaults {
            let actual = SceneOverlay.navigationBarColorScheme(
                liveGlass: true,
                colorScheme: .light,
                backdropIsBrightInLight: SceneOverlay.isBrightInLightMode(journeyID: journeyID)
            )
            #expect(actual == expected, "\(journeyID)")
        }
    }
}
