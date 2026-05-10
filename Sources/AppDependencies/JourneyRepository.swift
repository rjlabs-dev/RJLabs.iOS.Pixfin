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
    /// `freshwater_drift`, `tropical_reef_swim`, `deep_sea_descent` —
    /// the second journey per theme (`quiet_pond`, `sunset_reef`,
    /// `bioluminescent_drift`) is reachable only via the "Pick a scene"
    /// step at tank creation.
    func defaultJourney(for theme: SpeciesTheme) -> Journey
}

// MARK: - Bundled implementation

public struct BundledJourneyRepository: JourneyRepository {

    public static let shared = BundledJourneyRepository()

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
        public static let freshwaterDrift        = "freshwater_drift"
        public static let quietPond              = "quiet_pond"
        public static let tropicalReefSwim       = "tropical_reef_swim"
        public static let sunsetReef             = "sunset_reef"
        public static let deepSeaDescent         = "deep_sea_descent"
        public static let bioluminescentDrift    = "bioluminescent_drift"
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
        Journey(
            id: JourneyID.tropicalReefSwim,
            theme: .tropicalReef,
            keyframes: Self.makeKeyframes(
                gradientColorIDs: Self.tropicalReefStops,
                hueRamp: { Double($0) * 8.0 },           // 0/8/16/24/32/40
                particle: .bubbles,
                intensityRamp: { progress in 0.10 + progress * 0.50 },
                particleSpeed: 1.0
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
                hueRamp: { 20.0 + Double($0) * 10.0 },   // 20/30/40/50/60/70
                particle: .bubbles,
                intensityRamp: { progress in 0.80 - progress * 0.60 },
                particleSpeed: 1.0
            ),
            isPremium: true,
            displayNameKey: "Journey.SunsetReef.Name",
            descriptionKey: "Journey.SunsetReef.Description"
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
                intensityRamp: { progress in progress * 0.90 },
                particleSpeed: 0.4
            ),
            isPremium: true,
            displayNameKey: "Journey.BioluminescentDrift.Name",
            descriptionKey: "Journey.BioluminescentDrift.Description"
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
        public static let liveValue: any JourneyRepository & Sendable = BundledJourneyRepository.shared
        /// Tests use the bundled catalog by default because the journey
        /// catalog is pure read-only data — no I/O, no side effects, no
        /// async work. Tests that need to assert "no journey access
        /// happened" override with `UnimplementedJourneyRepository`; tests
        /// that need a specific journey shape can override with their own
        /// stub. Without this, swift-dependencies emits a "missing
        /// testValue" runtime warning and TCA's `TestStore` treats that
        /// warning as a test failure.
        public static var testValue: any JourneyRepository & Sendable {
            BundledJourneyRepository.shared
        }
    }
}
