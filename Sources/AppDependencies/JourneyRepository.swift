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

    /// All journeys whose `theme` matches. Used by the future "Pick a scene"
    /// step to populate the picker grid for the user-selected theme.
    func journeys(in theme: SpeciesTheme) -> [Journey]

    /// Looks up a journey by id, returning `nil` if not found. Render paths
    /// should fall back to `defaultJourney(for:)` on miss.
    func journey(id: Journey.ID) -> Journey?

    /// The canonical first-pick journey for a theme. Always returns a value
    /// (the catalog guarantees at least one journey per theme). v1 defaults:
    /// `freshwater-drift`, `tropical-reef-swim`, `deep-sea-descent` —
    /// the second journey per theme (`quiet-pond`, `sunset-reef`,
    /// `bioluminescent-drift`) is reachable only via the "Pick a scene"
    /// step at tank creation.
    func defaultJourney(for theme: SpeciesTheme) -> Journey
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
        public static let tropicalReefSwim       = "tropical-reef-swim"
        public static let sunsetReef             = "sunset-reef"
        public static let moonlitReef            = "moonlit-reef"
        public static let deepSeaDescent         = "deep-sea-descent"
        public static let bioluminescentDrift    = "bioluminescent-drift"
        public static let marineSnow             = "marine-snow"
    }

    /// The bundled catalog. Order is the public display order in the
    /// "Pick a scene" picker (default-per-theme first within each biome).
    ///
    /// v1 authoring shortcut: every journey reuses the existing 4-stop theme
    /// gradient at every keyframe, then differentiates via the per-segment
    /// hue ramp + the `ParticleConfig` (kind, intensity ramp, speed). Future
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
                particle: .bubbles,
                intensityRamp: { progress in 0.10 + progress * 0.50 },
                particleSpeed: 1.0
            ),
            isPremium: false,
            displayNameKey: "Journey.FreshwaterDrift.Name",
            descriptionKey: "Journey.FreshwaterDrift.Description"
        ),
        Journey(
            id: JourneyID.quietPond,
            theme: .freshwater,
            keyframes: Self.makeKeyframes(
                gradientColorIDs: Self.freshwaterStops,
                hueRamp: { Double($0) * 4.0 - 12.0 },    // -12/-8/-4/0/4/8
                particle: .pollen,
                intensityRamp: { progress in 0.20 + progress * 0.40 },
                particleSpeed: 0.6
            ),
            isPremium: false,
            displayNameKey: "Journey.QuietPond.Name",
            descriptionKey: "Journey.QuietPond.Description"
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
                particle: .bubbles,                      // calm bubbles, clearly present from day 1
                intensityRamp: { progress in 0.50 + progress * 0.25 },  // 0.50 → 0.75, visible even at the start
                particleSpeed: 0.5                        // slow, gentle rise (not a fast stream)
            ),
            isPremium: true,
            displayNameKey: "Journey.TropicalReefSwim.Name",
            descriptionKey: "Journey.TropicalReefSwim.Description"
        ),
        Journey(
            id: JourneyID.sunsetReef,
            theme: .tropicalReef,
            keyframes: Self.makeKeyframes(
                gradientColorIDs: Self.tropicalReefStops,
                hueRamp: { 18.0 + Double($0) * 4.0 },    // 18/22/26/30/34/38 — warm golden band, held clear of the green wrap
                particle: .pollen,                       // gold motes adrift in low light, not bubbles
                intensityRamp: { progress in 0.45 - progress * 0.10 },  // 0.45 → 0.35, calm settling dusk
                particleSpeed: 0.6                        // slow, languid drift
            ),
            isPremium: true,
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
                intensityRamp: { progress in 0.18 + progress * 0.27 },  // 0.18 → 0.45 — sparse, calm shimmer; understated vs the abyssal biolum field
                particleSpeed: 0.5                        // slow, suspended drift
            ),
            isPremium: true,
            displayNameKey: "Journey.MoonlitReef.Name",
            descriptionKey: "Journey.MoonlitReef.Description"
        ),

        // MARK: Deep Sea
        Journey(
            id: JourneyID.deepSeaDescent,
            theme: .deepSea,
            keyframes: Self.makeKeyframes(
                gradientColorIDs: Self.deepSeaStops,
                hueRamp: { Double($0) * 8.0 },           // 0/8/16/24/32/40
                particle: .bubbles,
                intensityRamp: { progress in 0.10 + progress * 0.50 },
                particleSpeed: 1.0
            ),
            isPremium: true,
            displayNameKey: "Journey.DeepSeaDescent.Name",
            descriptionKey: "Journey.DeepSeaDescent.Description"
        ),
        Journey(
            id: JourneyID.bioluminescentDrift,
            theme: .deepSea,
            keyframes: Self.makeKeyframes(
                gradientColorIDs: Self.deepSeaStops,
                hueRamp: { Double($0) * -10.0 },         // 0/-10/-20/-30/-40/-50
                particle: .bioluminescence,
                intensityRamp: { progress in 0.25 + progress * 0.45 },  // 0.25 → 0.70 — visible from day 1, matches Marine Snow's ceiling so the trio sits in a coherent density band
                particleSpeed: 0.4
            ),
            isPremium: true,
            displayNameKey: "Journey.BioluminescentDrift.Name",
            descriptionKey: "Journey.BioluminescentDrift.Description"
        ),
        Journey(
            id: JourneyID.marineSnow,
            theme: .deepSea,
            keyframes: Self.makeKeyframes(
                // Reuses the dark Deep Sea stops; the distinct look comes from
                // the marine-snow particle (pale detritus drifting down) over a
                // near-neutral palette, setting it apart from Descent (warm
                // bubbles) and Bioluminescent Drift (violet glow).
                gradientColorIDs: Self.deepSeaStops,
                hueRamp: { Double($0) * -3.0 },          // 0/-3/-6/-9/-12/-15 — barely-there cool deepening
                particle: .marineSnow,                   // pale organic detritus, slow steady fall
                intensityRamp: { progress in 0.40 + progress * 0.30 },  // 0.40 → 0.70 — present from day 1, gently thickening
                particleSpeed: 0.5                        // slow, suspended drift
            ),
            isPremium: true,
            displayNameKey: "Journey.MarineSnow.Name",
            descriptionKey: "Journey.MarineSnow.Description"
        ),
    ]

    private static let freshwaterStops = [
        "Theme.Freshwater.Stop1",
        "Theme.Freshwater.Stop2",
        "Theme.Freshwater.Stop3",
        "Theme.Freshwater.Stop4",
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

    /// Builds the `segmentsPerBar + 1` keyframe sequence shared by every v1
    /// journey. Callers supply the gradient stops, per-segment hue ramp,
    /// particle kind, intensity ramp, and particle speed; all other keyframe
    /// fields (scenery, parallax, lighting) stay empty. The v1 placeholder
    /// renderer ignores those empty fields; future renderers paint them when
    /// authored. Schema is additive — no migration cost when complex
    /// journeys land later.
    private static func makeKeyframes(
        gradientColorIDs: [String],
        hueRamp: (Int) -> Double,
        particle: ParticleKind,
        intensityRamp: (Double) -> Double,
        particleSpeed: Double,
        segmentsPerBar: Int = 5
    ) -> [Keyframe] {
        let segments = max(1, segmentsPerBar)
        return (0...segments).map { segment in
            let progress = Double(segment) / Double(segments)
            return Keyframe(
                segment: segment,
                gradientColorIDs: gradientColorIDs,
                hueShiftDegrees: hueRamp(segment),
                particleConfig: ParticleConfig(
                    kind: particle,
                    intensity: intensityRamp(progress),
                    speed: particleSpeed
                )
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
