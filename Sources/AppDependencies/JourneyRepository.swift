import Dependencies
import Foundation
import Models

/// Read-only catalog of every journey the app ships with.
///
/// Like `SpeciesRepository`, this is a bundled-content provider: the live
/// implementation reads a hard-coded catalog at process boot, and there's
/// no write path. Tanks reference journeys by `id` (string), so the catalog
/// must be permanent — see `Journey`'s "permanent registry rule" comment
/// for the rationale.
///
/// Lookup contract:
///  - `journey(id:)` returns the matching catalog entry or `nil` if the id
///    is unknown. Tank rendering uses `defaultJourney(for:)` as a fallback
///    so a missing-id (e.g., bundle was rolled back below the version that
///    introduced the journey) still yields a valid scene.
///  - `defaultJourney(for:)` always returns a journey for the given theme;
///    every theme has at least one bundled journey. Acts as the seed
///    selection for the "Pick a scene" picker step and as the fallback when
///    rendering an archived tank whose journey id is unknown to the current
///    bundle.
public protocol JourneyRepository: Sendable {

    /// Every journey bundled with this build, in stable display order.
    func allJourneys() -> [Journey]

    /// All journeys whose `theme` matches, including any the "Pick a scene" step
    /// greys out while weather is on (`Journey.excludesWeather`): that rule depends
    /// on a setting, and this catalog is read-only.
    func journeys(in theme: SpeciesTheme) -> [Journey]

    /// Looks up a journey by id, returning `nil` if not found. Render paths
    /// should fall back to `defaultJourney(for:)` on miss.
    func journey(id: Journey.ID) -> Journey?

    /// The canonical first-pick journey for a theme. Always returns a value
    /// (the catalog guarantees at least one journey per theme). Defaults:
    /// `freshwater-drift`, `tropical-reef-swim`, `deep-sea-descent`,
    /// `dragon-gate`, `flooded-forest` — every other journey in a theme
    /// (`quiet-pond`, `still-water`, `sunset-reef`, `moonlit-reef`, `bioluminescent-drift`,
    /// `marine-snow`, Satoyama's other four and Amazon's other four) is
    /// reachable only via the "Pick a scene" step at tank creation.
    func defaultJourney(for theme: SpeciesTheme) -> Journey
}

public extension JourneyRepository {

    /// The scene a tank is currently swimming, packed by value for a renderer
    /// that cannot reach this catalog — the share cards, which live in
    /// `SharedUI` and so have no way to resolve a journey id themselves.
    ///
    /// Falls back to the theme's default journey on a miss, mirroring what every
    /// render path already does with `journey(id:)`, so a card never loses its
    /// water to an id that has drifted out of the catalog.
    func scene(journeyID: Journey.ID, theme: SpeciesTheme, progress: Double) -> JourneyScene {
        let resolved = journey(id: journeyID) ?? defaultJourney(for: theme)
        return JourneyScene(journey: resolved, progress: progress)
    }
}

// MARK: - Bundled implementation

public struct BundledJourneyRepository: JourneyRepository {

    public init() {}

    public func allJourneys() -> [Journey] { Self.catalog }

    public func journeys(in theme: SpeciesTheme) -> [Journey] {
        Self.catalog.filter { $0.theme == theme }
    }

    public func journey(id: Journey.ID) -> Journey? {
        Self.catalog.first { $0.id == id }
    }

    public func defaultJourney(for theme: SpeciesTheme) -> Journey {
        // Catalog is hand-authored to guarantee a default per theme. The
        // force-unwrap is acceptable because shipping without a default for
        // every CaseIterable theme would fail the bundled-catalog tests
        // (when those tests land) — a missing default is a build-time bug,
        // not a runtime condition.
        Self.catalog.first { $0.theme == theme && $0.id == Self.defaultID(for: theme) }
            ?? Self.catalog.first { $0.theme == theme }
            ?? Self.catalog[0]
    }

    /// Default journey id per theme. Hard-coded here (rather than flagged
    /// on `Journey`) because the "default" status is a property of the theme
    /// + catalog ordering, not of the journey itself — a journey could be
    /// the default in one app version and demoted in a later one without
    /// changing the journey's own data.
    private static func defaultID(for theme: SpeciesTheme) -> String {
        switch theme {
        case .freshwater:    return JourneyID.freshwaterDrift
        case .tropicalReef:  return JourneyID.tropicalReefSwim
        case .deepSea:       return JourneyID.deepSeaDescent
        case .satoyama:      return JourneyID.dragonGate
        case .amazon:        return JourneyID.floodedForest
        }
    }
}

// MARK: - Bundled catalog

extension BundledJourneyRepository {

    /// Stable ids for the v1 journeys. Exposed as a public namespace so call
    /// sites (Tank's tank-creation flow, tests, analytics) reference them by
    /// name rather than typo-prone string literals.
    public enum JourneyID {
        public static let freshwaterDrift        = "freshwater-drift"
        public static let quietPond              = "quiet-pond"
        public static let stillWater             = "still-water"
        public static let tropicalReefSwim       = "tropical-reef-swim"
        public static let sunsetReef             = "sunset-reef"
        public static let moonlitReef            = "moonlit-reef"
        public static let deepSeaDescent         = "deep-sea-descent"
        public static let bioluminescentDrift    = "bioluminescent-drift"
        public static let marineSnow             = "marine-snow"
        public static let dragonGate             = "dragon-gate"
        public static let fireflyDusk            = "firefly-dusk"
        public static let petalRaft              = "petal-raft"
        public static let mapleFall              = "maple-fall"
        public static let snowViewing            = "snow-viewing"
        public static let floodedForest          = "flooded-forest"
        public static let goldenShallows         = "golden-shallows"
        public static let riverStorm             = "river-storm"
        public static let blackwaterNight        = "blackwater-night"
        public static let nightLilies            = "night-lilies"
    }

    /// The bundled catalog. Order is the public display order in the
    /// "Pick a scene" picker (default-per-theme first within each biome).
    ///
    /// v1 authoring shortcut: every journey reuses the existing 4-stop theme
    /// gradient at every keyframe, then differentiates via the per-segment
    /// hue ramp + the particle kind. Future
    /// complex journeys (Titanic, kelp forest) can paint full per-segment
    /// palettes, scenery sprites, and lighting hints — the schema already
    /// supports it without migration.
    static let catalog: [Journey] = [
        // MARK: Freshwater
        Journey(
            id: JourneyID.freshwaterDrift,
            theme: .freshwater,
            keyframes: Self.makeKeyframes(
                gradientColorIDs: Self.freshwaterStops,
                hueRamp: { Double($0) * 8.0 },           // 0/8/16/24/32/40
                particle: .bubbles
            ),
            displayNameKey: "Journey.FreshwaterDrift.Name",
            descriptionKey: "Journey.FreshwaterDrift.Description"
        ),
        Journey(
            id: JourneyID.quietPond,
            theme: .freshwater,
            keyframes: Self.makeKeyframes(
                gradientColorIDs: Self.freshwaterStops,
                hueRamp: { Double($0) * 4.0 - 12.0 },    // -12/-8/-4/0/4/8
                // A mat of duckweed rather than pollen dots. Pollen drew the
                // shared 12pt circle at scale 0.3 — 3.6pt, joint-smallest in the
                // catalog — so the one free premium-feeling scene in the app was
                // also the most generic-looking thing in it. Duckweed is what a
                // pond still enough to be called quiet actually looks like, and
                // at ~16pt the fronds and their trailing roots are legible.
                //
                // `.pollen` survived this change on `sunset-reef` alone, and was
                // removed when `.salpChain` took that journey as well.
                particle: .duckweed
            ),
            displayNameKey: "Journey.QuietPond.Name",
            descriptionKey: "Journey.QuietPond.Description"
        ),
        Journey(
            id: JourneyID.stillWater,
            theme: .freshwater,
            keyframes: Self.makeKeyframes(
                // The app's "nothing chosen yet" water - the onboarding tour's
                // and the theme step's - offered as a tank of its own: the same
                // saturated teal stops and the same drifting silhouettes, so a
                // tank started here swims in the water its owner first met.
                // Spelled out rather than read from `SceneGradients`, which
                // lives in SharedUI, a target this one cannot import.
                gradientColorIDs: Self.stillWaterStops,
                hueRamp: { Double($0) * 2.0 },           // 0/2/4/6/8/10 - deepens a touch toward blue
                particle: .driftingCreatures
            ),
            displayNameKey: "Journey.StillWater.Name",
            descriptionKey: "Journey.StillWater.Description"
        ),

        // MARK: Tropical Reef
        // The three reef journeys read as a day → dusk → night set, each with
        // its own particle layer so they're distinct at a glance (not just a
        // hue tweak): crisp white bubbles → drifting gold motes → glowing
        // cyan plankton.
        Journey(
            id: JourneyID.tropicalReefSwim,
            theme: .tropicalReef,
            keyframes: Self.makeKeyframes(
                gradientColorIDs: Self.tropicalReefSwimStops,  // dedicated vivid turquoise palette
                hueRamp: { Double($0) * 4.0 },           // 0/4/8/12/16/20 — water deepens gently as you progress
                // A distant school rather than bubbles. Reefs have bait balls,
                // and this was one of three journeys still drawing the plain
                // shared dot — on the flagship *paid* daytime reef, which is the
                // worst place in the app to look generic. The school also gives
                // the scene depth that a rising particle cannot: fish hold their
                // depth and drift across, so they read as "behind the creature"
                // instead of "in front of the backdrop".
                particle: .baitfish
            ),
            displayNameKey: "Journey.TropicalReefSwim.Name",
            descriptionKey: "Journey.TropicalReefSwim.Description"
        ),
        Journey(
            id: JourneyID.sunsetReef,
            theme: .tropicalReef,
            keyframes: Self.makeKeyframes(
                gradientColorIDs: Self.tropicalReefStops,
                hueRamp: { 18.0 + Double($0) * 4.0 },    // 18/22/26/30/34/38 — warm golden band, held clear of the green wrap
                // A drifting chain of salps rather than gold motes. Pollen drew
                // the plain shared dot, which left the reef's one premium dusk
                // scene looking like the generic layer — and on paid content,
                // which is the worst place in the app to look generic.
                //
                // Pale cream rather than gold, deliberately: the water here runs
                // a warm golden band, and a gold particle disappears into it.
                particle: .salpChain
            ),
            displayNameKey: "Journey.SunsetReef.Name",
            descriptionKey: "Journey.SunsetReef.Description"
        ),
        Journey(
            id: JourneyID.moonlitReef,
            theme: .tropicalReef,
            keyframes: Self.makeKeyframes(
                // Dedicated moonlit palette — a luminous silver-blue surface
                // deepening to indigo navy — so this night reef reads as its
                // own scene, not a recolor of the deep-sea abyss. It used to
                // borrow the warm near-black Deep Sea stops + the cyan
                // `.bioluminescence` particle, which made it nearly identical
                // to `bioluminescent-drift`; the dedicated palette + the
                // silvery `.moonlight` glow are what separate the two. Theme
                // stays .tropicalReef so the reef species roster is offered.
                gradientColorIDs: Self.moonlitReefStops,
                hueRamp: { Double($0) * -3.0 },          // 0/-3/-6/-9/-12/-15 — gentle cool drift as night deepens (subtler than biolum-drift's -10 ramp)
                particle: .moonlight,                    // silvery moonlight glints, not the abyssal cyan glow
                lightRays: .moonlight                     // silver moonlight shafts slanting in from the upper-left
            ),
            displayNameKey: "Journey.MoonlitReef.Name",
            descriptionKey: "Journey.MoonlitReef.Description"
        ),

        // MARK: Deep Sea
        Journey(
            id: JourneyID.deepSeaDescent,
            theme: .deepSea,
            keyframes: Self.makeKeyframes(
                // Dedicated twilight-zone palette — a cyan-blue column, lit
                // enough up top that a dark creature (e.g. gulper eel) still
                // reads, deepening to navy. Distinct from Bioluminescent Drift
                // (warm near-black + cyan glow) and Marine Snow (cold slate +
                // falling snow).
                //
                // **No light rays.** It carried `.twilight` shafts for a long
                // time — they were called the scene's signature — and they are
                // gone: the descent is sold by the creatures rising past you and
                // by the gradient deepening, neither of which needs a lit ceiling
                // over them. Deep Sea now has no ray journey at all, which is the
                // right shape for a theme about being far under the light.
                gradientColorIDs: Self.deepSeaDescentStops,
                hueRamp: { Double($0) * -2.0 },          // 0/-2/-4/-6/-8/-10 — a gentle cool deepening as you sink
                // A comb jelly rising past you rather than a bubble doing it.
                // The upward travel is the mechanic: nothing moves the creature
                // during a descent, so the layer has to.
                //
                // With the shafts gone the jellies are the only thing in the
                // scene besides the gradient, which is why they are worth the
                // three tints — a single colour drifting through empty navy is a
                // thinner scene than this one wants to be.
                particle: .combJelly
            ),
            displayNameKey: "Journey.DeepSeaDescent.Name",
            descriptionKey: "Journey.DeepSeaDescent.Description"
        ),
        Journey(
            id: JourneyID.bioluminescentDrift,
            theme: .deepSea,
            keyframes: Self.makeKeyframes(
                gradientColorIDs: Self.deepSeaStops,
                hueRamp: { Double($0) * -10.0 },         // 0/-10/-20/-30/-40/-50
                particle: .bioluminescence
            ),
            displayNameKey: "Journey.BioluminescentDrift.Name",
            descriptionKey: "Journey.BioluminescentDrift.Description"
        ),
        Journey(
            id: JourneyID.marineSnow,
            theme: .deepSea,
            keyframes: Self.makeKeyframes(
                // Dedicated cold slate blue-gray palette (desaturated,
                // medium-dark so the falling snow reads crisply and a dark
                // creature stays visible) + a cool-white marine-snow fall.
                // Distinct from Descent (cyan-blue + light shafts) and
                // Bioluminescent Drift (warm near-black + cyan glow).
                gradientColorIDs: Self.marineSnowStops,
                hueRamp: { Double($0) * -2.0 },          // 0/-2/-4/-6/-8/-10 — barely-there cool deepening
                particle: .marineSnow                   // cool-white detritus, a real downward snowfall
            ),
            displayNameKey: "Journey.MarineSnow.Name",
            descriptionKey: "Journey.MarineSnow.Description"
        ),

        // MARK: Satoyama
        // Four of the five are a **year** rather than a depth — spring blossom,
        // summer firefly dusk, autumn maple, winter snow — which is the axis no
        // ocean theme has. `dragon-gate` is the fifth and is the theme's myth
        // rather than a season. Every one ships its own dedicated palette (the
        // first theme where that is true of all of them), so `Theme.Satoyama.*`
        // stays purely the gallery / picker identity green.
        Journey(
            id: JourneyID.dragonGate,
            theme: .satoyama,
            keyframes: Self.makeKeyframes(
                gradientColorIDs: Self.dragonGateStops,
                // 0/−12/−24/−36/−48/−58. Even 12° steps except the last, which
                // eases to 10 so the crest settles on gold instead of
                // overshooting into the oranges the autumn journey owns.
                hueRamp: { segment in segment < 5 ? Double(segment) * -12.0 : -58.0 },
                // Falling whitewater from the very first keyframe.
                //
                // **This journey used to open on a still pond.** Keyframes 0–1
                // drifted `.pollen` before switching to the cataract at 2, which
                // made it the only journey to change particle kind mid-run. It
                // was cut because of where the switch actually landed: the
                // keyframe is chosen from the *steps* fraction, so the falls did
                // not appear until 12,000 of a tank's 40,000 steps — the pond was
                // 30% of the journey and 100% of what a new user saw, and it drew
                // `.pollen`'s plain dot. The flagship Satoyama scene opened on the
                // least distinctive frame in the theme. Now it opens on the falls.
                //
                // Deliberately *not* `.bubbles`. Bubbles rise, so that layer
                // drifted along with the climbing carp and quietly worked against
                // the one thing this journey depicts; `.whitewater` falls past it,
                // which is what makes the ascent read as an ascent.
                particle: .whitewater,
                lightRays: .twilight
            ),
            displayNameKey: "Journey.DragonGate.Name",
            descriptionKey: "Journey.DragonGate.Description"
        ),
        Journey(
            id: JourneyID.fireflyDusk,
            theme: .satoyama,
            keyframes: Self.makeKeyframes(
                gradientColorIDs: Self.fireflyDuskStops,
                hueRamp: { Double($0) * 3.0 },            // 0/3/6/9/12/15 — dusk warms as it deepens
                particle: .fireflies,
                // A steady dusk: the fireflies are as many on the last step as
                // on the first. It leaned on the old density ramp harder than
                // any scene - a few early sparks becoming a swarm was the reward
                // for walking - and that ramp was retired for one standard, so
                // the walk is rewarded by the creature and the warming hue.
                lightRays: .moonlight
            ),
            displayNameKey: "Journey.FireflyDusk.Name",
            descriptionKey: "Journey.FireflyDusk.Description"
        ),
        Journey(
            id: JourneyID.petalRaft,
            theme: .satoyama,
            keyframes: Self.makeKeyframes(
                gradientColorIDs: Self.petalRaftStops,
                hueRamp: { Double($0) * 4.0 },            // 0/4/8/12/16/20 — rose deepens toward dusk
                particle: .petals
                // No light rays: 花筏 is a surface phenomenon, and shafts from
                // above would fight the petals for the eye.
            ),
            displayNameKey: "Journey.PetalRaft.Name",
            descriptionKey: "Journey.PetalRaft.Description"
        ),
        Journey(
            id: JourneyID.mapleFall,
            theme: .satoyama,
            keyframes: Self.makeKeyframes(
                gradientColorIDs: Self.mapleFallStops,
                hueRamp: { Double($0) * -4.0 },           // 0/−4/−8/−12/−16/−20 — persimmon toward deep red
                particle: .leaves,
                lightRays: .twilight
            ),
            displayNameKey: "Journey.MapleFall.Name",
            descriptionKey: "Journey.MapleFall.Description"
        ),
        Journey(
            id: JourneyID.snowViewing,
            theme: .satoyama,
            keyframes: Self.makeKeyframes(
                gradientColorIDs: Self.snowViewingStops,
                // The flattest ramp in the catalog. A snow scene that visibly
                // changes hue stops reading as cold, and the snowfall holds
                // steady like every particle layer, so the progression here is
                // the creature's.
                hueRamp: { Double($0) * -2.0 },           // 0/−2/−4/−6/−8/−10
                particle: .snow
                // No light rays: an overcast winter sky has no shafts in it.
            ),
            displayNameKey: "Journey.SnowViewing.Name",
            descriptionKey: "Journey.SnowViewing.Description"
        ),

        // MARK: Amazon
        // Two daylight scenes on the theme's own jungle-green stops and two
        // night scenes on dedicated palettes — the freshwater arrangement
        // (`freshwater-drift` / `quiet-pond`) rather than Satoyama's, where
        // every journey ships its own stops.
        //
        // **The hue ramps are deliberately flat**, and this is the one thing not
        // to "improve". The usable green window is about 31° wide, and the
        // theme gradient already spends 10 of it (Stop1 120° → Stop4 129°). A
        // Satoyama-sized rotation would walk Stop1 down into `dragon-gate`'s
        // 93° or Stop4 up into the Kelp Garden scene's 140°. Amazon's journeys
        // differentiate on **particles and rays**, not on hue travel — which is
        // why each has a distinct particle kind. Golden Shallows is not on the
        // green at all: it has a sandy-gold palette of its own, so the theme
        // shows two greens rather than three.
        Journey(
            id: JourneyID.floodedForest,
            theme: .amazon,
            keyframes: Self.makeKeyframes(
                gradientColorIDs: Self.amazonStops,
                hueRamp: { Double($0) * -1.0 },           // 0/−1/−2/−3/−4/−5 — the flattest ramp in the catalog
                particle: .seedfall,
                lightRays: .canopy
            ),
            displayNameKey: "Journey.FloodedForest.Name",
            descriptionKey: "Journey.FloodedForest.Description"
        ),
        Journey(
            id: JourneyID.goldenShallows,
            theme: .amazon,
            keyframes: Self.makeKeyframes(
                gradientColorIDs: Self.goldenShallowsStops,
                // The environment stays identical at every step count. Sunlit
                // sand under clear shallow water, its own palette: on the theme
                // green it was a third green scene beside Flooded Forest and
                // River Storm. Rain, lightning and thunder belong to live weather.
                hueRamp: { _ in 0 },
                particle: .shrimp
            ),
            displayNameKey: "Journey.GoldenShallows.Name",
            descriptionKey: "Journey.GoldenShallows.Description"
        ),
        Journey(
            id: JourneyID.blackwaterNight,
            theme: .amazon,
            keyframes: Self.makeKeyframes(
                gradientColorIDs: Self.blackwaterNightStops,
                hueRamp: { Double($0) * 1.0 },            // 0/1/2/3/4/5 — barely moves; the dark does the work
                particle: .eyeshine,
                // The emptiness *is* the effect here - a handful of eye-pairs
                // watching from the dark is unnerving, a field of them is fairy
                // lights. **This scene's first stage is the particle standard**:
                // every journey is drawn at the density and pace these eyes had
                // on a fresh tank. That density carried a 0.81 correction for the
                // eyes' contrast on near-black water; it lives in the standard
                // now rather than on this journey, so no journey trims anything.
                lightRays: .moonlight
            ),
            displayNameKey: "Journey.BlackwaterNight.Name",
            descriptionKey: "Journey.BlackwaterNight.Description"
        ),
        Journey(
            id: JourneyID.nightLilies,
            theme: .amazon,
            keyframes: Self.makeKeyframes(
                gradientColorIDs: Self.nightLiliesStops,
                hueRamp: { Double($0) * -1.0 },           // 0/−1/−2/−3/−4/−5 — magenta easing toward violet
                particle: .lilypetal
            ),
            displayNameKey: "Journey.NightLilies.Name",
            descriptionKey: "Journey.NightLilies.Description"
        ),
        // Last in its theme, so a scene that is greyed out while weather is on never
        // sits between two that can be chosen. Selectable only while weather is off, and
        // it keeps weather off while it runs
        // (`Journey.excludesWeather`): the storm here and the one a forecast would
        // draw above it fill the same water.
        Journey(
            id: JourneyID.riverStorm,
            theme: .amazon,
            keyframes: Self.makeKeyframes(
                gradientColorIDs: Self.amazonStops,
                // Starts offset **warm** and crosses zero as the storm lands —
                // quiet-pond's shape, and the reason this journey can share the
                // theme gradient without reading as Flooded Forest: the two travel
                // through it in opposite directions from different starting
                // points. Pre-storm light is warm; the squall cools it.
                hueRamp: { 4.0 - Double($0) * 2.0 },       // +4/+2/0/−2/−4/−6
                particle: .rainstrike,
                // The one journey whose particle layer is not the shared ambient
                // field, and the one drawn off the particle standard. Rain enters
                // at the top edge and dies a third of the way down, at its own
                // pace and density (`TankParticleDriver.rainSpeed` /
                // `rainCoverage`): at the standard a third of the screen takes
                // ten seconds to fall and buys two or three drops, which is slow
                // bubbles rather than a storm. Like every layer it holds the same
                // from the first step to the last.
                //
                // The journey still progresses; it just does it in light rather
                // than in weather. The hue ramp above is the whole arc, warm
                // pre-storm light crossing to cold as the squall lands.
                motion: .fallingBand(travelFraction: 1.0 / 3.0)
            ),
            displayNameKey: "Journey.RiverStorm.Name",
            descriptionKey: "Journey.RiverStorm.Description"
        ),
    ]

    private static let freshwaterStops = [
        "Theme.Freshwater.Stop1",
        "Theme.Freshwater.Stop2",
        "Theme.Freshwater.Stop3",
        "Theme.Freshwater.Stop4",
    ]

    /// Still Water, the scene of every screen where no biome has been chosen
    /// yet, as a journey. Vivid in both appearances, so it keeps white chrome.
    private static let stillWaterStops = [
        "Scene.StillWater.Stop1",
        "Scene.StillWater.Stop2",
        "Scene.StillWater.Stop3",
        "Scene.StillWater.Stop4",
    ]

    private static let tropicalReefStops = [
        "Theme.TropicalReef.Stop1",
        "Theme.TropicalReef.Stop2",
        "Theme.TropicalReef.Stop3",
        "Theme.TropicalReef.Stop4",
    ]

    /// Reef Swim ships its own vivid turquoise palette instead of the shared
    /// teal theme stops, so the default tropical scene reads as clear,
    /// distinct daytime water and calm white bubbles stay visible against it.
    /// Sunset Reef keeps the warm theme gradient; Moonlit Reef ships its own
    /// dedicated moonlit palette (below). The `Theme.TropicalReef.*` stops
    /// stay the theme's gallery / theme-picker identity color, untouched.
    private static let tropicalReefSwimStops = [
        "Journey.TropicalReefSwim.Stop1",
        "Journey.TropicalReefSwim.Stop2",
        "Journey.TropicalReefSwim.Stop3",
        "Journey.TropicalReefSwim.Stop4",
    ]

    /// Moonlit Reef ships its own night-water palette — a luminous silver-blue
    /// surface deepening to indigo navy — instead of borrowing the warm
    /// near-black Deep Sea stops. That reuse made the scene almost
    /// indistinguishable from `bioluminescent-drift` (same dark gradient +
    /// same cyan glow); this cool-blue palette, paired with the silvery
    /// `.moonlight` particle, is what makes the moonlit reef its own scene
    /// while `bioluminescent-drift` stays the warm-black abyss.
    private static let moonlitReefStops = [
        "Journey.MoonlitReef.Stop1",
        "Journey.MoonlitReef.Stop2",
        "Journey.MoonlitReef.Stop3",
        "Journey.MoonlitReef.Stop4",
    ]

    private static let deepSeaStops = [
        "Theme.DeepSea.Stop1",
        "Theme.DeepSea.Stop2",
        "Theme.DeepSea.Stop3",
        "Theme.DeepSea.Stop4",
    ]

    /// Deep Sea Descent ships its own cyan-blue twilight-zone palette (lit at
    /// the top, deepening to navy) instead of the shared warm-near-black Deep
    /// Sea stops, so the three deep-sea journeys read as three distinct scenes
    /// rather than one gradient. Bioluminescent Drift keeps the
    /// `Theme.DeepSea.*` stops — its warm-black abyss is unchanged.
    private static let deepSeaDescentStops = [
        "Journey.DeepSeaDescent.Stop1",
        "Journey.DeepSeaDescent.Stop2",
        "Journey.DeepSeaDescent.Stop3",
        "Journey.DeepSeaDescent.Stop4",
    ]

    /// Marine Snow ships a cold, desaturated slate blue-gray palette so its
    /// falling snow reads crisply and the scene is distinct from Descent's
    /// saturated blue and the Bioluminescent Drift abyss.
    private static let marineSnowStops = [
        "Journey.MarineSnow.Stop1",
        "Journey.MarineSnow.Stop2",
        "Journey.MarineSnow.Stop3",
        "Journey.MarineSnow.Stop4",
    ]

    // MARK: Satoyama palettes
    //
    // Every Satoyama journey ships its own stops — none render over
    // `Theme.Satoyama.*`, which stays the gallery / picker identity green.
    // Measured at Stop2 the five sit at 93° / 276° / 340° / 30° / 45°, each
    // clearing its nearest already-shipped palette by at least 17°; eight of
    // the ten palettes that predate this theme are packed into the 186°–231°
    // arc, because everything before Satoyama is ocean.

    /// Dragon Gate: a green mountain-stream palette, **not** the fire-red the
    /// 登竜門 legend suggests to a Western eye. Three reasons, and the last is
    /// the one that settles it. The ryū is a *water* deity (Ryūjin); 青龍
    /// Seiryū, the Azure Dragon of the East, is canonically blue-green and
    /// canonically spring; and the fire-breathing red dragon is a European
    /// import. Mechanically: koi is red-on-white, so on warm water the theme's
    /// flagship species dissolves into its own background. The −58° ramp is
    /// what carries the myth instead, landing on gold at the crest — which is
    /// exactly where the transformation happens.
    private static let dragonGateStops = [
        "Journey.DragonGate.Stop1",
        "Journey.DragonGate.Stop2",
        "Journey.DragonGate.Stop3",
        "Journey.DragonGate.Stop4",
    ]

    /// Firefly Dusk: deep purple twilight — the only violet-dominant palette
    /// in the app, and the darkest of the five, so the yellow-green
    /// `.fireflies` glow has something to burn against. The one Satoyama
    /// journey deliberately kept *out* of `SceneOverlay.brightInLightJourneyIDs`,
    /// so its over-water chrome stays white even in Light mode.
    private static let fireflyDuskStops = [
        "Journey.FireflyDusk.Stop1",
        "Journey.FireflyDusk.Stop2",
        "Journey.FireflyDusk.Stop3",
        "Journey.FireflyDusk.Stop4",
    ]

    /// Petal Raft: rose-pink water. **A stylisation, not a mistake** — real
    /// 花筏 is petals rafting on green-brown water. Pixfin is a 2D cartoon and
    /// Reef Swim's turquoise is exactly as stylised; pink is the single most
    /// unclaimed slot in the app's palette space and makes the strongest
    /// paywall tile in the catalog. Don't "correct" it to brown.
    private static let petalRaftStops = [
        "Journey.PetalRaft.Stop1",
        "Journey.PetalRaft.Stop2",
        "Journey.PetalRaft.Stop3",
        "Journey.PetalRaft.Stop4",
    ]

    /// Maple Fall: warm persimmon. The tightest pairing in the whole catalog —
    /// 17° from `Theme.TropicalReef` at Stop2 and closer at Stop1 — and it
    /// survives on saturation (61% against 37%) and on trajectory: TropicalReef
    /// runs 22° → 13° → **174° → 178°**, abandoning warm for teal halfway down,
    /// while this stays warm all the way to the floor. They diverge exactly
    /// where a gradient is read, which is why the near-miss is acceptable.
    private static let mapleFallStops = [
        "Journey.MapleFall.Stop1",
        "Journey.MapleFall.Stop2",
        "Journey.MapleFall.Stop3",
        "Journey.MapleFall.Stop4",
    ]

    /// Snow Viewing: warm-neutral near-greyscale (7% saturation), the least
    /// saturated palette in the app. Paired with the flattest hue ramp for the
    /// same reason — a winter scene that visibly shifts hue stops reading as
    /// cold.
    private static let snowViewingStops = [
        "Journey.SnowViewing.Stop1",
        "Journey.SnowViewing.Stop2",
        "Journey.SnowViewing.Stop3",
        "Journey.SnowViewing.Stop4",
    ]

    // MARK: Amazon palettes
    //
    // Three: Flooded Forest and River Storm render over the theme's own stops,
    // and the other three journeys ship dedicated palettes. Measured at Stop2
    // the four Amazon palettes sit at 124° / 47° / 250° / 295°.

    /// The theme's jungle green, doing double duty: the gallery / picker
    /// identity **and** the water `flooded-forest` and `river-storm` render
    /// over. It is 18° off the Kelp Garden scene, 31° off `dragon-gate` and 47°
    /// off Satoyama's moss, so the app's four green-ish palettes stay separable.
    private static let amazonStops = [
        "Theme.Amazon.Stop1",
        "Theme.Amazon.Stop2",
        "Theme.Amazon.Stop3",
        "Theme.Amazon.Stop4",
    ]

    /// Golden Shallows: sunlit sand under clear shallow water, pale straw at
    /// the surface deepening to amber. It sits in the chartreuse-to-gold window
    /// the ocean themes leave empty: 47° at Stop2, beside `snow-viewing`'s 45°
    /// but at five times its saturation (38% against 7%), and 17° short of
    /// `maple-fall`'s 30°, which is persimmon and runs the other way, toward
    /// red. Light in Light mode, so it keeps dark over-water chrome.
    private static let goldenShallowsStops = [
        "Journey.GoldenShallows.Stop1",
        "Journey.GoldenShallows.Stop2",
        "Journey.GoldenShallows.Stop3",
        "Journey.GoldenShallows.Stop4",
    ]

    /// Blackwater Night: indigo, and **dark even in its Light variant** — the
    /// `firefly-dusk` precedent. Tannin-stained river water at night is close to
    /// black, and the amber eyeshine needs something genuinely dark to burn
    /// against. Kept out of `SceneOverlay.brightInLightJourneyIDs` for the same
    /// reason firefly-dusk is.
    ///
    /// Its Stop4 lands 8° from firefly-dusk's, the tightest pairing in the
    /// catalog — both are the *floor* of their gradient, which is where hues
    /// converge. They separate on brightness instead (V15 against V29), and
    /// they belong to different themes, so they only ever meet on the paywall
    /// strip.
    private static let blackwaterNightStops = [
        "Journey.BlackwaterNight.Stop1",
        "Journey.BlackwaterNight.Stop2",
        "Journey.BlackwaterNight.Stop3",
        "Journey.BlackwaterNight.Stop4",
    ]

    /// Night Lilies: magenta at the surface easing to violet at depth. Takes the
    /// widest window left in the app's palette space, which is also why the
    /// lily field is *not* the obvious green — green here would fight both the
    /// theme gradient and the yellow-green frog, and there was nothing to gain
    /// from a fourth green.
    private static let nightLiliesStops = [
        "Journey.NightLilies.Stop1",
        "Journey.NightLilies.Stop2",
        "Journey.NightLilies.Stop3",
        "Journey.NightLilies.Stop4",
    ]

    /// Builds the `segmentsPerBar + 1` keyframe sequence shared by every v1
    /// journey. Callers supply the gradient stops, per-segment hue ramp,
    /// particle kind; all other keyframe fields (scenery, parallax, lighting)
    /// stay empty. Neither density nor speed is authorable - every journey is
    /// drawn at the renderer's one standard, the same at every keyframe, so what
    /// differentiates two scenes is the gradient, the hue ramp, the particle kind
    /// and the light rays. The v1 placeholder renderer ignores those empty
    /// fields; future renderers paint them when authored. Schema is additive —
    /// no migration cost when complex journeys land later.
    private static func makeKeyframes(
        gradientColorIDs: [String],
        hueRamp: (Int) -> Double,
        particle: ParticleKind,
        motion: ParticleMotion = .ambient,
        lightRays: LightRays? = nil,
        segmentsPerBar: Int = 5
    ) -> [Keyframe] {
        makeKeyframes(
            gradientColorIDs: gradientColorIDs,
            hueRamp: hueRamp,
            lightRays: lightRays,
            segmentsPerBar: segmentsPerBar
        ) { _, _ in
            // The same layer at every keyframe: kind and motion, and a pace trim
            // left at 1.0, the standard itself.
            ParticleConfig(kind: particle, motion: motion)
        }
    }

    /// The general form: the particle layer is resolved **per keyframe**, so a
    /// journey could change its particle kind at a segment boundary. How much of
    /// the layer there is, and how fast it moves, is the renderer's standard at
    /// every segment regardless.
    ///
    /// `ParticleConfig` has always lived on `Keyframe` rather than on `Journey`
    /// precisely so this was possible. **No shipped journey currently uses it**:
    /// `dragon-gate` briefly did — a still pond that became a waterfall — but
    /// that opening was cut, so every journey in the catalog is single-kind
    /// again and reaches this through the convenience overload above.
    ///
    /// It is kept rather than inlined because the convenience overload is
    /// written in terms of it, which leaves exactly one keyframe-construction
    /// path instead of two that can drift. Treat the switching capability as
    /// supported-but-unexercised: the next journey that wants it works, but
    /// nothing is currently guarding it.
    ///
    /// The closure receives both the raw `segment` index and the normalized
    /// `progress` fraction, so a phase boundary ("switch at keyframe 2") can be
    /// written against whichever reads better.
    private static func makeKeyframes(
        gradientColorIDs: [String],
        hueRamp: (Int) -> Double,
        lightRays: LightRays? = nil,
        segmentsPerBar: Int = 5,
        particleForSegment: (Int, Double) -> ParticleConfig
    ) -> [Keyframe] {
        let segments = max(1, segmentsPerBar)
        return (0...segments).map { segment in
            let progress = Double(segment) / Double(segments)
            return Keyframe(
                segment: segment,
                gradientColorIDs: gradientColorIDs,
                hueShiftDegrees: hueRamp(segment),
                particleConfig: particleForSegment(segment, progress),
                lightRays: lightRays
            )
        }
    }
}

// MARK: - Dependency registration

extension DependencyValues {

    public var journeyRepository: any JourneyRepository & Sendable {
        get { self[JourneyRepositoryKey.self] }
        set { self[JourneyRepositoryKey.self] = newValue }
    }

    public enum JourneyRepositoryKey: DependencyKey {
        public static let liveValue: any JourneyRepository & Sendable = BundledJourneyRepository()
        /// Tests use the bundled catalog by default because the journey
        /// catalog is pure read-only data — no I/O, no side effects, no
        /// async work. Tests that need to assert "no journey access
        /// happened" override with `UnimplementedJourneyRepository`; tests
        /// that need a specific journey shape can override with their own
        /// stub. Without this, swift-dependencies emits a "missing
        /// testValue" runtime warning and TCA's `TestStore` treats that
        /// warning as a test failure.
        public static var testValue: any JourneyRepository & Sendable {
            BundledJourneyRepository()
        }
    }
}
